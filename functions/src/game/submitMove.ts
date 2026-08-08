import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { apply, fromDoc, toDocUpdate } from "../engine/rules";

/**
 * The authoritative move path, used by ranked games.
 *
 * Casual play writes directly to Firestore for latency; ranked players have an
 * incentive to cheat and will accept the extra ~200ms.
 */
export const submitMove = onCall<{
  gameId: string;
  ply: number;
  slot: number;
}>({ enforceAppCheck: false }, async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "sign in first");

  const { gameId, ply, slot } = req.data ?? {};
  if (typeof gameId !== "string" || !Number.isInteger(slot)) {
    throw new HttpsError("invalid-argument", "bad payload");
  }

  const db = getFirestore();
  const gameRef = db.doc(`games/${gameId}`);

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(gameRef);
    if (!snap.exists) throw new HttpsError("not-found", "no such game");
    const doc = snap.data()!;

    const seat = (doc.seats ?? []).findIndex((s: any) => s?.uid === uid);
    if (seat < 0) throw new HttpsError("permission-denied", "not a player");
    if (doc.status !== "active") {
      throw new HttpsError("failed-precondition", "game not active");
    }
    if (doc.turn !== seat) {
      throw new HttpsError("failed-precondition", "not your turn");
    }
    // Replay guard: a duplicate submission of the same move is stale, not a
    // second move.
    if (Number.isInteger(ply) && doc.moveCount !== ply) {
      throw new HttpsError("aborted", "stale ply");
    }

    const state = fromDoc(doc);
    let next;
    try {
      next = apply(state, slot);
    } catch (err) {
      throw new HttpsError("failed-precondition", String((err as Error).message));
    }

    const moveRef = gameRef
      .collection("moves")
      .doc(String(state.moveCount).padStart(3, "0"));

    tx.update(gameRef, {
      ...toDocUpdate(next),
      lastSlot: slot,
      lastMoveSeat: seat,
      status: next.result ? "finished" : "active",
      turnStartedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      ...(next.result ? { finishedAt: FieldValue.serverTimestamp() } : {}),
    });
    tx.create(moveRef, {
      seat,
      slot,
      at: FieldValue.serverTimestamp(),
    });

    return { ok: true, result: next.result ?? null };
  });
});
