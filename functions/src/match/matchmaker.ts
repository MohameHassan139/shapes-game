import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";

interface Ticket {
  id: string;
  uid: string;
  playerCount: number;
  mode: string;
  rating: number;
  createdAt: number;
}

/**
 * Widening schedule. A tight band at first so early matches are fair, then
 * progressively looser so nobody waits forever.
 */
function bandFor(waitSeconds: number): number {
  if (waitSeconds < 15) return 100;
  if (waitSeconds < 30) return 200;
  if (waitSeconds < 60) return 400;
  return Number.POSITIVE_INFINITY;
}

/** After this long with no group, offer a bot-filled game instead. */
const BOT_FILL_AFTER_SECONDS = 90;

export const runMatchmaker = onSchedule("every 1 minutes", async () => {
  const db = getFirestore();
  const now = Date.now();

  const snap = await db
    .collection("matchmaking")
    .where("status", "==", "searching")
    .orderBy("createdAt")
    .limit(500)
    .get();

  const buckets = new Map<string, Ticket[]>();
  for (const doc of snap.docs) {
    const d = doc.data();
    const key = `${d.mode}_${d.playerCount}`;
    const ticket: Ticket = {
      id: doc.id,
      uid: d.uid,
      playerCount: Number(d.playerCount),
      mode: String(d.mode),
      rating: Number(d.rating ?? 1200),
      createdAt: d.createdAt?.toMillis?.() ?? now,
    };
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key)!.push(ticket);
  }

  let created = 0;

  for (const [, tickets] of buckets) {
    tickets.sort((a, b) => a.rating - b.rating);
    const used = new Set<string>();

    for (const seed of tickets) {
      if (used.has(seed.id)) continue;
      const waited = (now - seed.createdAt) / 1000;
      const band = bandFor(waited);

      const group = [seed];
      for (const other of tickets) {
        if (group.length >= seed.playerCount) break;
        if (used.has(other.id) || other.id === seed.id) continue;
        if (other.uid === seed.uid) continue; // no self-matching
        if (Math.abs(other.rating - seed.rating) > band) continue;
        group.push(other);
      }

      if (group.length === seed.playerCount) {
        group.forEach((t) => used.add(t.id));
        await createGame(db, group);
        created++;
        continue;
      }

      // Not enough humans. At launch a 4-player ranked queue will not fill, so
      // offer bots rather than leaving the player staring at a spinner.
      if (waited >= BOT_FILL_AFTER_SECONDS) {
        group.forEach((t) => used.add(t.id));
        await createGame(db, group, true);
        created++;
      }
    }
  }

  if (created > 0) logger.info("matchmaker", { games: created });
});

async function createGame(
  db: FirebaseFirestore.Firestore,
  group: Ticket[],
  fillWithBots = false
): Promise<void> {
  const playerCount = group[0].playerCount;
  const gameRef = db.collection("games").doc();

  const profiles = await Promise.all(
    group.map((t) => db.doc(`users/${t.uid}`).get())
  );

  // Shuffle so seat 0 — and therefore the first-move advantage — is random.
  const shuffled = group
    .map((t, i) => ({ t, p: profiles[i] }))
    .sort(() => Math.random() - 0.5);

  const seats = shuffled.map((entry, seat) => ({
    seat,
    uid: entry.t.uid,
    name: entry.p.data()?.displayName ?? "Player",
    avatarId: entry.p.data()?.avatarId ?? "default",
    isBot: false,
    connected: true,
    rating: entry.t.rating,
  }));

  while (fillWithBots && seats.length < playerCount) {
    seats.push({
      seat: seats.length,
      uid: null as unknown as string,
      name: `Prime ${seats.length}`,
      avatarId: "bot_4",
      isBot: true,
      connected: true,
      rating: 1200,
    });
  }

  const batch = db.batch();
  batch.set(gameRef, {
    // A bot in the game means it can never be ranked.
    mode: fillWithBots ? "casual" : group[0].mode,
    status: "active",
    config: { playerCount, conditions: {}, teams: false },
    seats,
    playerUids: group.map((t) => t.uid),
    board: {},
    // No `remaining` field: Firestore rejects arrays of arrays, and the engine
    // derives the piece counts from the board anyway (see parseGame).
    turn: 0,
    moveCount: 0,
    turnDurationSec: 60,
    result: null,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    turnStartedAt: FieldValue.serverTimestamp(),
  });

  for (const t of group) {
    batch.update(db.doc(`matchmaking/${t.id}`), {
      status: "matched",
      gameId: gameRef.id,
    });
  }

  await batch.commit();
}
