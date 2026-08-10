/**
 * End-to-end check of every Firestore path the app uses, against the REAL
 * deployed rules, driven by two anonymous users.
 *
 *   node firebase/test/live_smoke.js
 *
 * rules.test.js is the thorough suite, but it needs the Firestore emulator and
 * therefore a JDK. This needs neither: it signs in for real and mirrors the
 * exact write shapes in lib/data/*.dart, so a pass means the client's writes
 * are accepted as they are actually sent. Run it after touching
 * firestore.rules, the indexes, or any repository write.
 *
 * It writes real documents. The paths it created are printed at the end with
 * the command to remove them — the rules forbid client deletes, by design.
 */
const fs = require('fs');
const path = require('path');

const services = JSON.parse(
  fs.readFileSync(
    path.join(__dirname, '..', '..', 'android', 'app', 'google-services.json'),
    'utf8',
  ),
);
const PROJECT = services.project_info.project_id;
const KEY = services.client[0].api_key[0].current_key;
const ROOT = `projects/${PROJECT}/databases/(default)/documents`;
const BASE = `https://firestore.googleapis.com/v1/${ROOT}`;

let pass = 0;
let fail = 0;
const created = [];

async function signIn(label) {
  const r = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${KEY}`,
    { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"returnSecureToken":true}' },
  );
  const d = await r.json();
  if (!d.idToken) throw new Error(`sign-in failed for ${label}: ${JSON.stringify(d)}`);
  return { uid: d.localId, H: { Authorization: `Bearer ${d.idToken}`, 'Content-Type': 'application/json' } };
}

/** expect: 'ok' the write must succeed, 'denied' it must be rejected. */
async function check(label, expect, doIt) {
  let status, body;
  try {
    const r = await doIt();
    status = r.status;
    body = await r.text();
  } catch (e) {
    status = 0;
    body = String(e);
  }
  const ok = status >= 200 && status < 300;
  const good = expect === 'ok' ? ok : !ok;
  if (good) {
    pass++;
    console.log(`  PASS  ${label}${expect === 'denied' ? ' (correctly denied)' : ''}`);
  } else {
    fail++;
    console.log(`  FAIL  ${label} -> HTTP ${status}\n        ${body.replace(/\s+/g, ' ').slice(0, 220)}`);
  }
  return { ok, body };
}

const S = (stringValue) => ({ stringValue });
const I = (n) => ({ integerValue: String(n) });
const B = (booleanValue) => ({ booleanValue });
const M = (fields) => ({ mapValue: { fields } });
const A = (values) => ({ arrayValue: { values } });

const profileFields = (name) => ({
  displayName: S(name), nameLower: S(name.toLowerCase()), tag: S('4821'),
  avatarId: S('default'), isAnonymous: B(true), locale: S('en'),
  rating: M({ casual: I(1200), ranked: I(1200), rd: I(350) }),
  stats: M({ played: I(0), won: I(0), lost: I(0), drawn: I(0), streak: I(0), bestStreak: I(0) }),
  settings: M({ allowStrangerChat: B(false), allowSpectators: B(true) }),
  flags: M({ tutorialDone: B(false), banned: B(false) }),
});

const seat = (n, uid, name, isBot = false) => M({
  seat: I(n), name: S(name), uid: uid ? S(uid) : { nullValue: null },
  avatarId: S('default'), isBot: B(isBot), connected: B(true),
});

const post = (H, path, fields) =>
  fetch(`${BASE}/${path}`, { method: 'POST', headers: H, body: JSON.stringify({ fields }) });

/** A commit with an update mask, which is how the SDK's update()/set(merge) land. */
const commit = (H, writes) =>
  fetch(`https://firestore.googleapis.com/v1/${ROOT}:commit`, {
    method: 'POST', headers: H, body: JSON.stringify({ writes }),
  });

const upd = (doc, fields, mask, transforms) => ({
  update: { name: `${ROOT}/${doc}`, fields },
  updateMask: { fieldPaths: mask },
  ...(transforms ? { updateTransforms: transforms } : {}),
  currentDocument: { exists: true },
});
const now = (fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' });

async function main() {
  const alice = await signIn('alice');
  const bob = await signIn('bob');
  console.log(`alice=${alice.uid}\nbob=${bob.uid}\n`);

  console.log('— profiles —');
  await check('alice creates her profile', 'ok', () =>
    post(alice.H, `users?documentId=${alice.uid}`, profileFields('AliceDiag')));
  await check('bob creates his profile', 'ok', () =>
    post(bob.H, `users?documentId=${bob.uid}`, profileFields('BobDiag')));
  await check('alice cannot write bob\'s profile', 'denied', () =>
    post(alice.H, `users?documentId=${bob.uid}_x`, profileFields('Fake')));

  console.log('\n— presence (new rule) —');
  await check('alice publishes presence', 'ok', () =>
    commit(alice.H, [upd(`users/${alice.uid}`,
      { presence: M({ state: S('online'), gameId: { nullValue: null } }) },
      ['presence'], [now('presence.updatedAt'), now('lastSeenAt')])]));
  await check('alice cannot inflate her own rating', 'denied', () =>
    commit(alice.H, [upd(`users/${alice.uid}`,
      { rating: M({ casual: I(9999) }) }, ['rating'])]));

  console.log('\n— private room: create, join, start —');
  const gameId = 'diagRoom' + Date.now();
  const code = 'ZZ' + String(Date.now()).slice(-4);
  await check('alice creates a waiting game', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/games/${gameId}`, fields: {
        mode: S('private'), status: S('waiting'), hostUid: S(alice.uid), code: S(code),
        config: M({ playerCount: I(2), conditions: M({ sameSize: B(true), ordered: B(true), concentric: B(true) }), teams: B(false) }),
        seats: A([seat(0, alice.uid, 'AliceDiag')]), playerUids: A([S(alice.uid)]),
        board: M({}), turn: I(0), moveCount: I(0), turnDurationSec: I(60), result: { nullValue: null },
      } },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`games/${gameId}`);
  await check('alice registers the room code', 'ok', () =>
    post(alice.H, `rooms?documentId=${code}`, { gameId: S(gameId), hostUid: S(alice.uid) }));
  created.push(`rooms/${code}`);
  await check('bob cannot register a room as alice', 'denied', () =>
    post(bob.H, `rooms?documentId=${code}X`, { gameId: S(gameId), hostUid: S(alice.uid) }));

  await check('bob claims seat 1, game goes active', 'ok', () =>
    commit(bob.H, [upd(`games/${gameId}`, {
      seats: A([seat(0, alice.uid, 'AliceDiag'), seat(1, bob.uid, 'BobDiag')]),
      playerUids: A([S(alice.uid), S(bob.uid)]),
      status: S('active'),
    }, ['seats', 'playerUids', 'status'], [now('turnStartedAt'), now('updatedAt')])]));

  console.log('\n— moves —');
  await check('alice (seat 0, her turn) plays slot 4', 'ok', () =>
    commit(alice.H, [upd(`games/${gameId}`, {
      board: M({ 4: I(0) }), moveCount: I(1), lastSlot: I(4), lastMoveSeat: I(0), turn: I(1),
    }, ['board.`4`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('alice cannot move again out of turn', 'denied', () =>
    commit(alice.H, [upd(`games/${gameId}`, {
      board: M({ 4: I(0), 5: I(0) }), moveCount: I(2), lastSlot: I(5), lastMoveSeat: I(0), turn: I(0),
    }, ['board.`5`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('bob cannot claim a slot for alice', 'denied', () =>
    commit(bob.H, [upd(`games/${gameId}`, {
      board: M({ 4: I(0), 7: I(0) }), moveCount: I(2), lastSlot: I(7), lastMoveSeat: I(1), turn: I(0),
    }, ['board.`7`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('bob replies with slot 7', 'ok', () =>
    commit(bob.H, [upd(`games/${gameId}`, {
      board: M({ 4: I(0), 7: I(1) }), moveCount: I(2), lastSlot: I(7), lastMoveSeat: I(1), turn: I(0),
    }, ['board.`7`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('alice cannot overwrite an occupied slot', 'denied', () =>
    commit(alice.H, [upd(`games/${gameId}`, {
      board: M({ 4: I(0), 7: I(0) }), moveCount: I(3), lastSlot: I(7), lastMoveSeat: I(0), turn: I(1),
    }, ['board.`7`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('bob writes the move audit record', 'ok', () =>
    post(bob.H, `games/${gameId}/moves?documentId=001`, { seat: I(1), slot: I(7) }));

  console.log('\n— resign —');
  await check('bob resigns', 'ok', () =>
    commit(bob.H, [upd(`games/${gameId}`, {
      status: S('finished'),
      result: M({ type: S('forfeit'), seat: I(1), reason: S('resign') }),
    }, ['status', 'result'], [now('finishedAt'), now('updatedAt')])]));
  await check('alice votes for a rematch', 'ok', () =>
    commit(alice.H, [upd(`games/${gameId}`,
      { rematch: M({ votes: M({ [alice.uid]: B(true) }) }) },
      ['rematch'], [now('updatedAt')])]));

  console.log('\n— abandoned game —');
  // Built the legitimate way — create waiting, join to activate — because the
  // rules refuse a client-authored `active` game, and now also force
  // `turnStartedAt` to the server clock on activation. That means the deadline
  // cannot be faked and the wait below has to be real.
  const openStalled = async (id, turnSeconds) => {
    await commit(alice.H, [{
      update: { name: `${ROOT}/games/${id}`, fields: {
        mode: S('private'), status: S('waiting'), hostUid: S(alice.uid),
        config: M({ playerCount: I(2), conditions: M({}), teams: B(false) }),
        seats: A([seat(0, alice.uid, 'AliceDiag')]),
        playerUids: A([S(alice.uid)]),
        board: M({}), turn: I(0), moveCount: I(0),
        turnDurationSec: I(turnSeconds), result: { nullValue: null },
      } },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]);
    created.push(`games/${id}`);
    return commit(bob.H, [upd(`games/${id}`, {
      seats: A([seat(0, alice.uid, 'AliceDiag'), seat(1, bob.uid, 'BobDiag')]),
      playerUids: A([S(alice.uid), S(bob.uid)]), status: S('active'),
    }, ['seats', 'playerUids', 'status'], [now('turnStartedAt'), now('updatedAt')])]);
  };

  const claim = (who, id, seatIndex) => () =>
    commit(who.H, [upd(`games/${id}`, {
      status: S('finished'),
      result: M({ type: S('forfeit'), seat: I(seatIndex), reason: S('disconnect') }),
    }, ['status', 'result'], [now('finishedAt'), now('updatedAt')])]);

  const fresh = 'diagFresh' + Date.now();
  await check('a game whose turn just started', 'ok', () => openStalled(fresh, 60));
  await check('bob cannot claim while alice still has time', 'denied',
    claim(bob, fresh, 0));

  const gone = 'diagGone' + Date.now();
  // turnDurationSec 0, so the claim window is only the 20 s grace.
  await check('a game alice never moves in', 'ok', () => openStalled(gone, 0));
  await check('bob cannot claim before the grace elapses', 'denied',
    claim(bob, gone, 0));
  // Writing a forfeit against your *own* seat is just a resign and is allowed
  // — so the negative that matters is the player on move trying to forfeit
  // somebody else, which is neither a resign nor an abandonment.
  await check('the player on move cannot forfeit the other player', 'denied',
    claim(alice, gone, 1));

  process.stdout.write('  ...waiting out the 20 s grace period\n');
  await new Promise((r) => setTimeout(r, 22_000));
  await check('bob claims the win against the vanished player', 'ok',
    claim(bob, gone, 0));

  const backdate = 'diagBackdate' + Date.now();
  await check('a joiner cannot backdate the first turn', 'denied', async () => {
    await commit(alice.H, [{
      update: { name: `${ROOT}/games/${backdate}`, fields: {
        mode: S('private'), status: S('waiting'), hostUid: S(alice.uid),
        config: M({ playerCount: I(2), conditions: M({}), teams: B(false) }),
        seats: A([seat(0, alice.uid, 'AliceDiag')]),
        playerUids: A([S(alice.uid)]),
        board: M({}), turn: I(0), moveCount: I(0), turnDurationSec: I(0),
        result: { nullValue: null },
      } },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]);
    created.push(`games/${backdate}`);
    return commit(bob.H, [upd(`games/${backdate}`, {
      seats: A([seat(0, alice.uid, 'AliceDiag'), seat(1, bob.uid, 'BobDiag')]),
      playerUids: A([S(alice.uid), S(bob.uid)]), status: S('active'),
      turnStartedAt: { timestampValue: new Date(Date.now() - 3600_000).toISOString() },
    }, ['seats', 'playerUids', 'status', 'turnStartedAt'], [now('updatedAt')])]);
  });

  console.log('\n— in-game chat —');
  await check('alice sends a game emote', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/games/${gameId}/chat/m1`, fields: { from: S(alice.uid), type: S('emote'), body: S('👏'), flagged: B(false) } },
      updateTransforms: [now('at')],
    }]));
  await check('bob cannot forge a message from alice', 'denied', () =>
    commit(bob.H, [{
      update: { name: `${ROOT}/games/${gameId}/chat/m2`, fields: { from: S(alice.uid), type: S('text'), body: S('spoof'), flagged: B(false) } },
      updateTransforms: [now('at')],
    }]));

  console.log('\n— quick match —');
  const lobbyId = 'diagLobby' + Date.now();
  await check('alice opens a public lobby', 'ok', () =>
    commit(alice.H, [{
      update: {
        name: `${ROOT}/games/${lobbyId}`, fields: {
          mode: S('public'), status: S('waiting'), hostUid: S(alice.uid),
          config: M({ playerCount: I(2), conditions: M({ sameSize: B(true), ordered: B(true), concentric: B(true) }), teams: B(false) }),
          seats: A([seat(0, alice.uid, 'AliceDiag')]), playerUids: A([S(alice.uid)]),
          board: M({}), turn: I(0), moveCount: I(0), turnDurationSec: I(60), result: { nullValue: null },
        },
      },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`games/${lobbyId}`);

  const q = await fetch(`https://firestore.googleapis.com/v1/${ROOT}:runQuery`, {
    method: 'POST', headers: bob.H,
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'games' }],
        where: { compositeFilter: { op: 'AND', filters: [
          { fieldFilter: { field: { fieldPath: 'mode' }, op: 'EQUAL', value: S('public') } },
          { fieldFilter: { field: { fieldPath: 'status' }, op: 'EQUAL', value: S('waiting') } },
          { fieldFilter: { field: { fieldPath: 'config.playerCount' }, op: 'EQUAL', value: I(2) } },
        ] } },
        orderBy: [{ field: { fieldPath: 'createdAt' }, direction: 'ASCENDING' }],
        limit: 10,
      },
    }),
  });
  const qText = await q.text();
  const found = q.ok && qText.includes(lobbyId);
  if (found) { pass++; console.log('  PASS  bob\'s quick-match query finds the lobby (composite index live)'); }
  else { fail++; console.log(`  FAIL  quick-match query -> HTTP ${q.status}\n        ${qText.replace(/\s+/g, ' ').slice(0, 300)}`); }

  await check('bob quick-matches into it', 'ok', () =>
    commit(bob.H, [upd(`games/${lobbyId}`, {
      seats: A([seat(0, alice.uid, 'AliceDiag'), seat(1, bob.uid, 'BobDiag')]),
      playerUids: A([S(alice.uid), S(bob.uid)]), status: S('active'),
    }, ['seats', 'playerUids', 'status'], [now('turnStartedAt'), now('updatedAt')])]));

  console.log('\n— lobby cancel + bot fill —');
  const solo = 'diagSolo' + Date.now();
  await check('alice opens a lobby to cancel', 'ok', () =>
    commit(alice.H, [{
      update: {
        name: `${ROOT}/games/${solo}`, fields: {
          mode: S('public'), status: S('waiting'), hostUid: S(alice.uid),
          config: M({ playerCount: I(2), conditions: M({}), teams: B(false) }),
          seats: A([seat(0, alice.uid, 'AliceDiag')]), playerUids: A([S(alice.uid)]),
          board: M({}), turn: I(0), moveCount: I(0), result: { nullValue: null },
        },
      },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`games/${solo}`);
  await check('bob cannot cancel alice\'s lobby', 'denied', () =>
    commit(bob.H, [upd(`games/${solo}`, { status: S('aborted') }, ['status'], [now('updatedAt')])]));
  await check('alice cancels her own lobby', 'ok', () =>
    commit(alice.H, [upd(`games/${solo}`, { status: S('aborted') }, ['status'], [now('updatedAt')])]));

  const botGame = 'diagBots' + Date.now();
  await check('alice opens a lobby for bot fill', 'ok', () =>
    commit(alice.H, [{
      update: {
        name: `${ROOT}/games/${botGame}`, fields: {
          mode: S('private'), status: S('waiting'), hostUid: S(alice.uid),
          config: M({ playerCount: I(2), conditions: M({}), teams: B(false) }),
          seats: A([seat(0, alice.uid, 'AliceDiag')]), playerUids: A([S(alice.uid)]),
          board: M({}), turn: I(0), moveCount: I(0), result: { nullValue: null },
        },
      },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`games/${botGame}`);
  await check('alice fills the empty seat with a bot and starts', 'ok', () =>
    commit(alice.H, [upd(`games/${botGame}`, {
      seats: A([seat(0, alice.uid, 'AliceDiag'), seat(1, null, 'Prime 1', true)]),
      status: S('active'),
    }, ['seats', 'status'], [now('turnStartedAt'), now('updatedAt')])]));
  await check('alice (seat 0) plays her own turn', 'ok', () =>
    commit(alice.H, [upd(`games/${botGame}`, {
      board: M({ 4: I(0) }), moveCount: I(1), lastSlot: I(4), lastMoveSeat: I(0), turn: I(1),
    }, ['board.`4`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('host drives the bot seat\'s turn', 'ok', () =>
    commit(alice.H, [upd(`games/${botGame}`, {
      board: M({ 4: I(0), 7: I(1) }), moveCount: I(2), lastSlot: I(7), lastMoveSeat: I(1), turn: I(0),
    }, ['board.`7`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('host cannot claim the bot\'s slot for herself', 'denied', () =>
    commit(alice.H, [upd(`games/${botGame}`, {
      board: M({ 4: I(0), 7: I(1), 9: I(0) }), moveCount: I(3), lastSlot: I(9), lastMoveSeat: I(1), turn: I(1),
    }, ['board.`9`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));
  await check('a non-host cannot drive the bot', 'denied', () =>
    commit(bob.H, [upd(`games/${botGame}`, {
      board: M({ 4: I(0), 7: I(1), 9: I(1) }), moveCount: I(3), lastSlot: I(9), lastMoveSeat: I(1), turn: I(0),
    }, ['board.`9`', 'moveCount', 'lastSlot', 'lastMoveSeat', 'turn'],
      [now('turnStartedAt'), now('updatedAt')])]));

  console.log('\n— friends —');
  const reqId = `${alice.uid}_${bob.uid}`;
  await check('alice sends bob a friend request', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/friendRequests/${reqId}`, fields: {
        from: S(alice.uid), to: S(bob.uid), fromName: S('AliceDiag'),
        participants: A([S(alice.uid), S(bob.uid)]), status: S('pending'),
      } },
      updateTransforms: [now('createdAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`friendRequests/${reqId}`);
  await check('alice cannot accept her own request', 'denied', () =>
    commit(alice.H, [upd(`friendRequests/${reqId}`, { status: S('accepted') }, ['status'])]));
  await check('bob accepts', 'ok', () =>
    commit(bob.H, [upd(`friendRequests/${reqId}`, { status: S('accepted') }, ['status'], [now('respondedAt')])]));
  await check('bob writes both friendship edges', 'ok', () =>
    commit(bob.H, [
      { update: { name: `${ROOT}/users/${bob.uid}/friends/${alice.uid}`, fields: { favorite: B(false) } }, updateTransforms: [now('since')] },
      { update: { name: `${ROOT}/users/${alice.uid}/friends/${bob.uid}`, fields: { favorite: B(false) } }, updateTransforms: [now('since')] },
    ]));

  console.log('\n— direct messages —');
  const chatId = [alice.uid, bob.uid].sort().join('_');
  await check('alice opens the chat thread', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/chats/${chatId}`, fields: {
        members: A([S([alice.uid, bob.uid].sort()[0]), S([alice.uid, bob.uid].sort()[1])]),
        lastMessage: M({ from: S(alice.uid), preview: S('gg') }),
      } },
      updateTransforms: [now('updatedAt')],
    }]));
  created.push(`chats/${chatId}`);
  await check('alice sends a message', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/chats/${chatId}/messages/m1`, fields: { from: S(alice.uid), type: S('text'), body: S('gg wp'), flagged: B(false) } },
      updateTransforms: [now('at')],
    }]));
  await check('alice edits her own message', 'ok', () =>
    commit(alice.H, [upd(`chats/${chatId}/messages/m1`,
      { body: S('gg wp!') }, ['body'], [now('editedAt')])]));
  await check('bob cannot edit alice\'s message', 'denied', () =>
    commit(bob.H, [upd(`chats/${chatId}/messages/m1`,
      { body: S('tampered') }, ['body'], [now('editedAt')])]));
  await check('an edit cannot rewrite the author', 'denied', () =>
    commit(alice.H, [upd(`chats/${chatId}/messages/m1`,
      { body: S('x'), from: S(bob.uid) }, ['body', 'from'], [now('editedAt')])]));
  await check('an edit must stamp editedAt', 'denied', () =>
    commit(alice.H, [upd(`chats/${chatId}/messages/m1`,
      { body: S('silent edit') }, ['body'])]));

  await check('alice invites bob to a room', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/chats/${chatId}/messages/inv1`, fields: { from: S(alice.uid), type: S('invite'), body: S('ZZ1234'), flagged: B(false) } },
      updateTransforms: [now('at')],
    }]));

  await check('bob cannot delete alice\'s message', 'denied', () =>
    fetch(`${BASE}/chats/${chatId}/messages/m1`, { method: 'DELETE', headers: bob.H }));
  await check('alice deletes her own message', 'ok', () =>
    fetch(`${BASE}/chats/${chatId}/messages/m1`, { method: 'DELETE', headers: alice.H }));

  const mallory = await signIn('mallory');
  await check('a stranger cannot read the thread', 'denied', () =>
    fetch(`${BASE}/chats/${chatId}/messages/inv1`, { headers: mallory.H }));

  console.log('\n— rematch —');
  const rematchId = 'diagRematch' + Date.now();
  await check('host creates the rematch game', 'ok', () =>
    commit(alice.H, [{
      update: { name: `${ROOT}/games/${rematchId}`, fields: {
        mode: S('private'), status: S('waiting'), hostUid: S(alice.uid),
        config: M({ playerCount: I(2), conditions: M({}), teams: B(false) }),
        // Seats rotate, so bob leads the rematch.
        seats: A([seat(0, bob.uid, 'BobDiag'), seat(1, alice.uid, 'AliceDiag')]),
        playerUids: A([S(alice.uid), S(bob.uid)]),
        board: M({}), turn: I(0), moveCount: I(0), result: { nullValue: null },
        rematchOf: S(gameId),
      } },
      updateTransforms: [now('createdAt'), now('updatedAt')],
      currentDocument: { exists: false },
    }]));
  created.push(`games/${rematchId}`);
  await check('host starts it immediately', 'ok', () =>
    commit(alice.H, [upd(`games/${rematchId}`, { status: S('active') },
      ['status'], [now('turnStartedAt'), now('updatedAt')])]));
  await check('host points the finished game at the rematch', 'ok', () =>
    commit(alice.H, [upd(`games/${gameId}`,
      { rematch: M({ votes: M({ [alice.uid]: B(true) }), gameId: S(rematchId) }) },
      ['rematch'], [now('updatedAt')])]));

  console.log(`\n${'='.repeat(52)}\n  ${pass} passed, ${fail} failed\n${'='.repeat(52)}`);
  console.log('\nRemove the documents this run created:\n');
  for (const p of created) {
    console.log(`  firebase firestore:delete "${p}" --project ${PROJECT} -r -f`);
  }
  if (fail > 0) process.exitCode = 1;
}

main().catch((e) => { console.log('FATAL', e); process.exitCode = 1; });
