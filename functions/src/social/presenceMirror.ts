import { getFirestore } from "firebase-admin/firestore";
import { onValueWritten } from "firebase-functions/v2/database";

/**
 * Mirrors RTDB presence into `users/{uid}.presence`.
 *
 * Why the mirror exists: a friends screen with 60 friends would otherwise need
 * 60 RTDB listeners. Mirroring makes it one Firestore query.
 *
 * Debounced, because a phone on a train flaps online/offline several times a
 * minute and every flap would otherwise be a write plus a fan-out to every
 * friend listening. This is the difference between a presence system that
 * costs nothing and one that dominates the bill.
 */
const DEBOUNCE_MS = 5000;

export const mirrorPresence = onValueWritten(
  { ref: "/status/{uid}", region: "us-central1" },
  async (event) => {
    const uid = event.params.uid as string;
    const after = event.data.after.val() as
      | { state?: string; gameId?: string | null; lastChanged?: number }
      | null;

    const db = getFirestore();
    const userRef = db.doc(`users/${uid}`);
    const snap = await userRef.get();
    if (!snap.exists) return;

    const current = snap.data()?.presence ?? {};
    const nextState = after?.state ?? "offline";
    const nextGameId = after?.gameId ?? null;

    // Drop no-op transitions outright.
    if (current.state === nextState && (current.gameId ?? null) === nextGameId) {
      return;
    }

    // Debounce: if we wrote very recently and the user is merely bouncing
    // between online and offline, wait for it to settle.
    const lastMirroredAt = current.updatedAt?.toMillis?.() ?? 0;
    const sinceLast = Date.now() - lastMirroredAt;
    if (sinceLast < DEBOUNCE_MS && nextState === "offline") {
      return;
    }

    // Respect the user's privacy setting: presence still flows into RTDB
    // because the game needs it for disconnect handling, but the publicly
    // readable field reports offline.
    const visible = snap.data()?.settings?.presenceVisible !== false;

    await userRef.set(
      {
        presence: {
          state: visible ? nextState : "offline",
          gameId: visible ? nextGameId : null,
          updatedAt: new Date(),
        },
      },
      { merge: true }
    );
  }
);
