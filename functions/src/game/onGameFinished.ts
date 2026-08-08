import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

import { updateRatings } from "../rating/glicko2";

/**
 * Fans a finished game out into stats, history, ratings and leaderboards.
 *
 * Idempotent: it bails if `settled` is already set, because Firestore triggers
 * can fire more than once.
 */
export const onGameFinished = onDocumentUpdated("games/{gameId}", async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  if (before.status === "finished" || after.status !== "finished") return;
  if (after.settled === true) return;

  const gameId = event.params.gameId as string;
  const db = getFirestore();
  const seats: any[] = after.seats ?? [];
  const result = after.result ?? null;
  const winnerSeat: number | null =
    result?.type === "win"
      ? Number(result.seat)
      : result?.type === "forfeit" && result.winnerSeat !== null
        ? Number(result.winnerSeat)
        : null;

  // Games containing a bot never touch ranked rating.
  const hasBot = seats.some((s) => s?.isBot === true);
  const ranked = after.mode === "ranked" && !hasBot;

  const batch = db.batch();

  for (const seat of seats) {
    if (!seat?.uid) continue;
    const won = winnerSeat === seat.seat;
    const drew = winnerSeat === null;

    batch.set(
      db.doc(`users/${seat.uid}`),
      {
        stats: {
          played: FieldValue.increment(1),
          won: FieldValue.increment(won ? 1 : 0),
          lost: FieldValue.increment(!won && !drew ? 1 : 0),
          drawn: FieldValue.increment(drew ? 1 : 0),
          streak: won ? FieldValue.increment(1) : 0,
        },
        lastSeenAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );

    batch.set(db.doc(`users/${seat.uid}/history/${gameId}`), {
      finishedAt: FieldValue.serverTimestamp(),
      playerCount: after.config?.playerCount ?? 2,
      mode: after.mode ?? "casual",
      seat: seat.seat,
      result: won ? "win" : drew ? "draw" : "loss",
      winCondition: result?.type === "win" ? conditionOf(result) : null,
      opponents: seats
        .filter((s) => s.seat !== seat.seat)
        .map((s) => ({ name: s.name, uid: s.uid ?? null, isBot: !!s.isBot })),
    });
  }

  batch.update(event.data!.after.ref, { settled: true });
  await batch.commit();

  if (ranked && winnerSeat !== null) {
    try {
      await updateRatings(seats, winnerSeat);
    } catch (err) {
      logger.error("rating update failed", { gameId, err });
    }
  }
});

/**
 * Which of the three win conditions fired, for the stats breakdown.
 *
 * Pattern ids are contiguous by family: 0..23 same size, 24..39 ordered,
 * 40..48 concentric. When a placement closed several at once, report the
 * rarest — same tie-break as `WinResult.kind` in the Dart engine, so the
 * client and the stored stats always agree.
 */
function conditionOf(result: any): string | null {
  const ids: number[] = result?.patternIds ?? [];
  if (ids.length === 0) return null;
  if (ids.some((id) => id >= 40)) return "concentric";
  if (ids.some((id) => id >= 24)) return "ordered";
  return "sameSize";
}
