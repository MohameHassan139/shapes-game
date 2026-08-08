import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import * as logger from "firebase-functions/logger";

/** Server-side copy, keyed by the recipient's locale. */
const COPY: Record<string, Record<string, string>> = {
  en: {
    friendRequestTitle: "New friend request",
    friendRequestBody: "{name} wants to be friends",
    yourTurnTitle: "Your turn",
    yourTurnBody: "It's your move against {name}",
  },
  ar: {
    friendRequestTitle: "طلب صداقة جديد",
    friendRequestBody: "{name} يريد إضافتك كصديق",
    yourTurnTitle: "دورك",
    yourTurnBody: "حان دورك في المباراة ضد {name}",
  },
};

function text(locale: string, key: string, vars: Record<string, string> = {}) {
  const table = COPY[locale] ?? COPY.en;
  let s = table[key] ?? COPY.en[key] ?? key;
  for (const [k, v] of Object.entries(vars)) s = s.replace(`{${k}}`, v);
  return s;
}

/** Hard cap so a busy day can never turn into a notification flood. */
const DAILY_CAP = 8;

async function send(
  uid: string,
  titleKey: string,
  bodyKey: string,
  vars: Record<string, string>,
  route: string
): Promise<void> {
  const db = getFirestore();
  const userSnap = await db.doc(`users/${uid}`).get();
  if (!userSnap.exists) return;
  const user = userSnap.data()!;

  const today = new Date().toISOString().slice(0, 10);
  const counterRef = db.doc(`users/${uid}/private/notifyCount`);
  const counter = await counterRef.get();
  const count = counter.data()?.[today] ?? 0;
  if (count >= DAILY_CAP) return;

  // Quiet hours, in the recipient's own locale-derived preference.
  const hour = new Date().getUTCHours();
  const quiet = user.settings?.quietHours ?? { from: 22, to: 8 };
  if (quiet.from > quiet.to ? hour >= quiet.from || hour < quiet.to
                            : hour >= quiet.from && hour < quiet.to) {
    return;
  }

  const tokensSnap = await db.doc(`users/${uid}/private/fcmTokens`).get();
  const tokens = Object.keys(tokensSnap.data() ?? {});
  if (tokens.length === 0) return;

  const locale = user.locale ?? "en";
  try {
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: {
        title: text(locale, titleKey, vars),
        body: text(locale, bodyKey, vars),
      },
      data: { route },
    });

    // Prune tokens the device no longer honours.
    const dead: Record<string, unknown> = {};
    res.responses.forEach((r, i) => {
      if (
        !r.success &&
        r.error?.code === "messaging/registration-token-not-registered"
      ) {
        dead[tokens[i]] = null;
      }
    });
    if (Object.keys(dead).length > 0) {
      await db.doc(`users/${uid}/private/fcmTokens`).set(dead, { merge: true });
    }

    await counterRef.set({ [today]: count + 1 }, { merge: true });
  } catch (err) {
    logger.error("fcm send failed", { uid, err });
  }
}

export const onFriendRequestCreated = onDocumentCreated(
  "friendRequests/{requestId}",
  async (event) => {
    const data = event.data?.data();
    if (!data || data.status !== "pending") return;
    await send(
      data.to,
      "friendRequestTitle",
      "friendRequestBody",
      { name: data.fromName ?? "Someone" },
      "/friends"
    );
  }
);
