/**
 * Firestore security-rules tests.
 *
 * Every rule gets a positive AND a negative case. The negatives are the point:
 * a rules file that only proves the happy path proves nothing.
 *
 *   cd firebase/test && npm ci && npm test
 */

const fs = require('fs');
const path = require('path');
const assert = require('assert');
const firebase = require('firebase/compat/app');
require('firebase/compat/firestore');
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');

/// `turnStartedAt` and `at` must equal `request.time`, so a client-side
/// `new Date()` can never satisfy them — the rule compares against the server
/// clock precisely so a client cannot invent a turn deadline.
const serverTime = () => firebase.firestore.FieldValue.serverTimestamp();

let env;

const ALICE = 'alice';
const BOB = 'bob';
const MALLORY = 'mallory';

const baseGame = (overrides = {}) => ({
  mode: 'casual',
  status: 'active',
  hostUid: ALICE,
  config: { playerCount: 2, conditions: {}, teams: false },
  seats: [
    { seat: 0, uid: ALICE, name: 'Alice', isBot: false, connected: true },
    { seat: 1, uid: BOB, name: 'Bob', isBot: false, connected: true },
  ],
  playerUids: [ALICE, BOB],
  board: {},
  // No `remaining`: Firestore rejects arrays of arrays, and the engine derives
  // the piece counts from the board.
  turn: 0,
  moveCount: 0,
  result: null,
  createdAt: new Date(),
  ...overrides,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-shapes',
    firestore: {
      rules: fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => env && env.cleanup());

beforeEach(async () => env.clearFirestore());

const as = (uid) => env.authenticatedContext(uid).firestore();
const admin = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

async function seedGame(overrides = {}) {
  await admin((db) => db.doc('games/g1').set(baseGame(overrides)));
}

describe('users', () => {
  it('lets a signed-in user create their own profile', async () => {
    await assertSucceeds(
      as(ALICE).doc(`users/${ALICE}`).set({
        displayName: 'Alice',
        nameLower: 'alice',
        tag: '1234',
        rating: { casual: 1200 },
        stats: { played: 0, won: 0 },
      })
    );
  });

  it('DENIES creating a profile for someone else', async () => {
    await assertFails(
      as(MALLORY).doc(`users/${ALICE}`).set({
        displayName: 'Alice',
        nameLower: 'alice',
        tag: '1234',
        rating: { casual: 1200 },
        stats: { played: 0, won: 0 },
      })
    );
  });

  it('DENIES creating a profile that starts with a boosted rating', async () => {
    await assertFails(
      as(ALICE).doc(`users/${ALICE}`).set({
        displayName: 'Alice',
        nameLower: 'alice',
        tag: '1234',
        rating: { casual: 3000 },
        stats: { played: 0, won: 0 },
      })
    );
  });

  it('DENIES a client writing its own rating or stats', async () => {
    await admin((db) =>
      db.doc(`users/${ALICE}`).set({ displayName: 'Alice', tag: '1' })
    );
    await assertFails(
      as(ALICE).doc(`users/${ALICE}`).update({ 'rating.casual': 2400 })
    );
    await assertFails(
      as(ALICE).doc(`users/${ALICE}`).update({ 'stats.won': 999 })
    );
  });

  it('allows the whitelisted profile fields', async () => {
    await admin((db) =>
      db.doc(`users/${ALICE}`).set({ displayName: 'Alice', tag: '1' })
    );
    await assertSucceeds(
      as(ALICE)
        .doc(`users/${ALICE}`)
        .update({ displayName: 'Alicia', nameLower: 'alicia' })
    );
  });

  it('DENIES reading another user private subcollection', async () => {
    await admin((db) =>
      db.doc(`users/${ALICE}/private/blocked`).set({ uids: [MALLORY] })
    );
    await assertFails(as(MALLORY).doc(`users/${ALICE}/private/blocked`).get());
    await assertSucceeds(as(ALICE).doc(`users/${ALICE}/private/blocked`).get());
  });
});

describe('games — move legality', () => {
  it('allows the seat to move to fill one empty slot', async () => {
    await seedGame();
    await assertSucceeds(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  // `lastSlot` is what names the claimed slot to the rules — the key set
  // cannot be indexed — so the two have to be kept honest about each other.
  it('DENIES a move whose lastSlot disagrees with the board', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 14,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES a move when it is not your turn', async () => {
    await seedGame();
    await assertFails(
      as(BOB).doc('games/g1').update({
        'board.13': 1,
        moveCount: 1,
        turn: 0,
        lastMoveSeat: 1,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES writing two slots in one update', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        'board.14': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES overwriting an occupied slot', async () => {
    await seedGame({ board: { 13: 1 }, moveCount: 1 });
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 2,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES claiming a slot for another seat', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 1,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES editing the seats array', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
        seats: [{ seat: 0, uid: ALICE, name: 'Cheater' }],
      })
    );
  });

  it('DENIES a client-supplied turnStartedAt', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: new Date(Date.now() + 3600_000),
      })
    );
  });

  it('DENIES a non-participant writing anything', async () => {
    await seedGame();
    await assertFails(
      as(MALLORY).doc('games/g1').update({
        'board.13': 0,
        moveCount: 1,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES skipping the move count', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1').update({
        'board.13': 0,
        moveCount: 5,
        turn: 1,
        lastMoveSeat: 0,
        lastSlot: 13,
        turnStartedAt: serverTime(),
      })
    );
  });

  it('DENIES creating a game that is already finished and won', async () => {
    await assertFails(
      as(MALLORY).doc('games/fake').set(
        baseGame({
          hostUid: MALLORY,
          status: 'finished',
          result: { type: 'win', seat: 0, patternIds: [0] },
        })
      )
    );
  });
});

describe('games — moves subcollection', () => {
  it('is append-only', async () => {
    await seedGame();
    await admin((db) =>
      db.doc('games/g1/moves/000').set({ seat: 0, slot: 13 })
    );
    await assertFails(
      as(ALICE).doc('games/g1/moves/000').update({ slot: 14 })
    );
    await assertFails(as(ALICE).doc('games/g1/moves/000').delete());
  });

  it('DENIES a move document with an out-of-range slot', async () => {
    await seedGame();
    await assertFails(
      as(ALICE).doc('games/g1/moves/000').set({ seat: 0, slot: 99 })
    );
  });

  it('DENIES writing a move document as another seat', async () => {
    await seedGame();
    await assertFails(
      as(BOB).doc('games/g1/moves/000').set({ seat: 0, slot: 13 })
    );
  });
});

describe('chat', () => {
  it('DENIES a message claiming to be from someone else', async () => {
    await admin((db) =>
      db.doc('chats/alice_bob').set({ members: [ALICE, BOB] })
    );
    await assertFails(
      as(ALICE).collection('chats/alice_bob/messages').add({
        from: BOB,
        type: 'text',
        body: 'hi',
        at: serverTime(),
      })
    );
  });

  it('DENIES a non-member reading the thread', async () => {
    await admin((db) =>
      db.doc('chats/alice_bob').set({ members: [ALICE, BOB] })
    );
    await assertFails(as(MALLORY).doc('chats/alice_bob').get());
  });

  it('DENIES a message over 300 characters', async () => {
    await admin((db) =>
      db.doc('chats/alice_bob').set({ members: [ALICE, BOB] })
    );
    await assertFails(
      as(ALICE).collection('chats/alice_bob/messages').add({
        from: ALICE,
        type: 'text',
        body: 'x'.repeat(301),
        at: serverTime(),
      })
    );
  });

  const seedMessage = (overrides = {}) =>
    admin(async (db) => {
      await db.doc('chats/alice_bob').set({ members: [ALICE, BOB] });
      await db.doc('chats/alice_bob/messages/m1').set({
        from: ALICE,
        type: 'text',
        body: 'oops',
        at: new Date(),
        ...overrides,
      });
    });

  it('an author may correct their own message', async () => {
    await seedMessage();
    await assertSucceeds(
      as(ALICE).doc('chats/alice_bob/messages/m1').update({
        body: 'fixed',
        editedAt: serverTime(),
      })
    );
  });

  it('DENIES editing somebody else\'s message', async () => {
    await seedMessage();
    await assertFails(
      as(BOB).doc('chats/alice_bob/messages/m1').update({
        body: 'tampered',
        editedAt: serverTime(),
      })
    );
  });

  it('DENIES a silent edit with no editedAt', async () => {
    await seedMessage();
    await assertFails(
      as(ALICE).doc('chats/alice_bob/messages/m1').update({ body: 'sneaky' })
    );
  });

  it('DENIES an edit that rewrites the author', async () => {
    await seedMessage();
    await assertFails(
      as(ALICE).doc('chats/alice_bob/messages/m1').update({
        body: 'x',
        from: BOB,
        editedAt: serverTime(),
      })
    );
  });

  it('DENIES an edit once the window has closed', async () => {
    await seedMessage({ at: new Date(Date.now() - 60 * 60 * 1000) });
    await assertFails(
      as(ALICE).doc('chats/alice_bob/messages/m1').update({
        body: 'too late',
        editedAt: serverTime(),
      })
    );
  });

  it('an author may delete their own message', async () => {
    await seedMessage();
    await assertSucceeds(as(ALICE).doc('chats/alice_bob/messages/m1').delete());
  });

  it('DENIES deleting somebody else\'s message', async () => {
    await seedMessage();
    await assertFails(as(BOB).doc('chats/alice_bob/messages/m1').delete());
  });
});

describe('friend requests', () => {
  it('requires the deterministic id', async () => {
    await assertSucceeds(
      as(ALICE).doc(`friendRequests/${ALICE}_${BOB}`).set({
        from: ALICE,
        to: BOB,
        participants: [ALICE, BOB],
        status: 'pending',
        createdAt: new Date(),
      })
    );
    await assertFails(
      as(ALICE).doc('friendRequests/whatever').set({
        from: ALICE,
        to: BOB,
        participants: [ALICE, BOB],
        status: 'pending',
        createdAt: new Date(),
      })
    );
  });

  it('DENIES sending a request as someone else', async () => {
    await assertFails(
      as(MALLORY).doc(`friendRequests/${ALICE}_${BOB}`).set({
        from: ALICE,
        to: BOB,
        participants: [ALICE, BOB],
        status: 'pending',
        createdAt: new Date(),
      })
    );
  });

  it('only the recipient may accept', async () => {
    await admin((db) =>
      db.doc(`friendRequests/${ALICE}_${BOB}`).set({
        from: ALICE,
        to: BOB,
        participants: [ALICE, BOB],
        status: 'pending',
        createdAt: new Date(),
      })
    );
    await assertFails(
      as(ALICE).doc(`friendRequests/${ALICE}_${BOB}`).update({ status: 'accepted' })
    );
    await assertSucceeds(
      as(BOB).doc(`friendRequests/${ALICE}_${BOB}`).update({ status: 'accepted' })
    );
  });
});

describe('matchmaking and leaderboards', () => {
  it('DENIES creating a ticket for another user', async () => {
    await assertFails(
      as(MALLORY).collection('matchmaking').add({
        uid: ALICE,
        playerCount: 2,
        mode: 'casual',
        status: 'searching',
      })
    );
  });

  it('DENIES flipping your own ticket to matched', async () => {
    await admin((db) =>
      db.doc('matchmaking/t1').set({
        uid: ALICE,
        playerCount: 2,
        mode: 'casual',
        status: 'searching',
      })
    );
    await assertFails(
      as(ALICE).doc('matchmaking/t1').update({ status: 'matched', gameId: 'g1' })
    );
    await assertSucceeds(
      as(ALICE).doc('matchmaking/t1').update({ status: 'cancelled' })
    );
  });

  it('leaderboards are read-only', async () => {
    await admin((db) =>
      db.doc('leaderboards/global/entries/alice').set({ rating: 1500 })
    );
    await assertSucceeds(
      as(ALICE).doc('leaderboards/global/entries/alice').get()
    );
    await assertFails(
      as(ALICE).doc('leaderboards/global/entries/alice').update({ rating: 9999 })
    );
  });
});

describe('default deny', () => {
  it('blocks an unmatched collection', async () => {
    await assertFails(as(ALICE).doc('secrets/x').get());
    await assertFails(as(ALICE).doc('secrets/x').set({ a: 1 }));
  });

  it('blocks unauthenticated access everywhere', async () => {
    const anon = env.unauthenticatedContext().firestore();
    await seedGame();
    await assertFails(anon.doc('games/g1').get());
    await assertFails(anon.doc(`users/${ALICE}`).get());
  });
});
