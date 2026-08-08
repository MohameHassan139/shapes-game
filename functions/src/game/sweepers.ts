import { getFirestore, FieldValue, Timestamp } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";

import { apply, fromDoc, toDocUpdate } from "../engine/rules";
import { FULL_BOARD, SIZE_MASK, SLOT_COUNT } from "../engine/masks";

/**
 * The only authority on turn timeouts.
 *
 * Client countdowns are cosmetic, so a device with a wrong clock can never
 * force a timeout on anyone.
 */
export const sweepTurnTimeouts = onSchedule("every 1 minutes", async () => {
  const db = getFirestore();
  const now = Date.now();

  const snap = await db
    .collection("games")
    .where("status", "==", "active")
    .orderBy("turnStartedAt")
    .limit(200)
    .get();

  for (const doc of snap.docs) {
    const data = doc.data();
    const started = (data.turnStartedAt as Timestamp | undefined)?.toMillis();
    const duration = Number(data.turnDurationSec ?? 0);
    if (!started || duration <= 0) continue;
    if (now < started + duration * 1000) continue;

    const strikes = Number(data.timeoutStrikes ?? 0) + 1;

    try {
      const state = fromDoc(data);
      const seat = state.turn;

      // Three strikes and the seat forfeits. A single timeout is a dropped
      // connection; three is someone who left.
      if (strikes >= 3) {
        const others = state.occupancy
          .map((_, i) => i)
          .filter((i) => i !== seat);
        await doc.ref.update({
          status: "finished",
          result: {
            type: "forfeit",
            seat,
            winnerSeat: others.length === 1 ? others[0] : null,
            reason: "timeout",
          },
          finishedAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
        continue;
      }

      // Auto-play a RANDOM legal move, not the best one. Timing out should
      // never be rewarded with engine-quality play.
      const slot = randomLegalSlot(state);
      if (slot === null) continue;

      const next = apply(state, slot);
      await doc.ref.update({
        ...toDocUpdate(next),
        lastSlot: slot,
        lastMoveSeat: seat,
        status: next.result ? "finished" : "active",
        timeoutStrikes: strikes,
        turnStartedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        ...(next.result ? { finishedAt: FieldValue.serverTimestamp() } : {}),
      });
      await doc.ref
        .collection("moves")
        .doc(String(state.moveCount).padStart(3, "0"))
        .set({ seat, slot, at: FieldValue.serverTimestamp(), auto: true });
    } catch (err) {
      logger.error("timeout sweep failed", { gameId: doc.id, err });
    }
  }
});

function randomLegalSlot(state: ReturnType<typeof fromDoc>): number | null {
  const occupied = state.occupancy.reduce((a, b) => a | b, 0);
  const empty = ~occupied & FULL_BOARD;
  const candidates: number[] = [];
  for (let slot = 0; slot < SLOT_COUNT; slot++) {
    if (!((empty >> slot) & 1)) continue;
    if (state.remaining[state.turn][slot % 3] <= 0) continue;
    if ((empty & SIZE_MASK[slot % 3]) === 0) continue;
    candidates.push(slot);
  }
  if (candidates.length === 0) return null;
  return candidates[Math.floor(Math.random() * candidates.length)];
}

/** Expires abandoned lobbies, dead rooms and stale matchmaking tickets. */
export const sweepStale = onSchedule("every 60 minutes", async () => {
  const db = getFirestore();
  const now = Timestamp.now();
  const hourAgo = Timestamp.fromMillis(now.toMillis() - 60 * 60 * 1000);

  const rooms = await db
    .collection("rooms")
    .where("expiresAt", "<", now)
    .limit(400)
    .get();
  const roomBatch = db.batch();
  rooms.docs.forEach((d) => roomBatch.delete(d.ref));
  await roomBatch.commit();

  const tickets = await db
    .collection("matchmaking")
    .where("status", "==", "searching")
    .where("createdAt", "<", hourAgo)
    .limit(400)
    .get();
  const ticketBatch = db.batch();
  tickets.docs.forEach((d) => ticketBatch.update(d.ref, { status: "expired" }));
  await ticketBatch.commit();

  const lobbies = await db
    .collection("games")
    .where("status", "==", "waiting")
    .where("createdAt", "<", hourAgo)
    .limit(200)
    .get();
  const lobbyBatch = db.batch();
  lobbies.docs.forEach((d) =>
    lobbyBatch.update(d.ref, { status: "aborted", abortReason: "expired" })
  );
  await lobbyBatch.commit();

  logger.info("sweepStale", {
    rooms: rooms.size,
    tickets: tickets.size,
    lobbies: lobbies.size,
  });
});
