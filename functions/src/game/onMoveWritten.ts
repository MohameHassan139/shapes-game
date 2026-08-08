import { getFirestore } from "firebase-admin/firestore";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

import { apply, fromDoc, parseConfig, replay, toDocUpdate } from "../engine/rules";

/**
 * Verifies every casual move against the real engine.
 *
 * The security rules can prove a write was structurally legal — right seat,
 * one empty slot, claimed for yourself — but they have no loops and no bitwise
 * operators, so they cannot evaluate the 49 win patterns. This closes that
 * gap: it replays the append-only move list, recomputes the board, and rolls
 * back anything that does not match. A client that lies about winning gets its
 * move reverted and the account flagged.
 */
export const onMoveWritten = onDocumentCreated(
  "games/{gameId}/moves/{ply}",
  async (event) => {
    const gameId = event.params.gameId as string;
    const db = getFirestore();
    const gameRef = db.doc(`games/${gameId}`);

    const snap = await gameRef.get();
    if (!snap.exists) return;
    const doc = snap.data()!;

    // Ranked games go through submitMove and are already authoritative.
    if (doc.mode === "ranked") return;

    const movesSnap = await gameRef.collection("moves").orderBy("__name__").get();
    const slots = movesSnap.docs.map((d) => Number(d.data().slot));

    let expected;
    try {
      expected = replay(parseConfig(doc.config), slots);
    } catch (err) {
      logger.error("illegal move list", { gameId, slots, err });
      await flagAndRollback(gameId, doc, slots, "illegal-move-list");
      return;
    }

    const update = toDocUpdate(expected);
    const storedBoard = doc.board ?? {};
    const expectedBoard = update.board as Record<string, number>;

    const boardMatches =
      Object.keys(storedBoard).length === Object.keys(expectedBoard).length &&
      Object.keys(expectedBoard).every(
        (k) => Number(storedBoard[k]) === expectedBoard[k]
      );

    const resultMatches =
      JSON.stringify(doc.result ?? null) === JSON.stringify(expected.result);

    if (boardMatches && resultMatches && doc.turn === expected.turn) return;

    logger.warn("state mismatch, correcting", {
      gameId,
      storedResult: doc.result ?? null,
      expectedResult: expected.result,
      boardMatches,
      turnMatches: doc.turn === expected.turn,
    });

    await gameRef.update({
      ...update,
      status: expected.result ? "finished" : "active",
      correctedAt: new Date(),
    });

    // A falsified win is the one mismatch worth flagging an account over.
    if (doc.result && !resultMatches && doc.result.type === "win") {
      const seat = Number(doc.result.seat);
      const uid = doc.seats?.[seat]?.uid;
      if (uid) {
        await db.doc(`users/${uid}`).set(
          { flags: { suspect: true, lastSuspectAt: new Date() } },
          { merge: true }
        );
      }
    }
  }
);

async function flagAndRollback(
  gameId: string,
  doc: FirebaseFirestore.DocumentData,
  slots: number[],
  reason: string
): Promise<void> {
  const db = getFirestore();
  await db.doc(`games/${gameId}`).update({
    status: "aborted",
    abortReason: reason,
    updatedAt: new Date(),
  });
  await db.collection("moderation").add({
    kind: "engine-mismatch",
    gameId,
    slots,
    reason,
    at: new Date(),
  });
}

export { apply, fromDoc };
