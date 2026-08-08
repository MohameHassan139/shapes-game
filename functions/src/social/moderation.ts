import { getFirestore } from "firebase-admin/firestore";
import { onDocumentCreated } from "firebase-functions/v2/firestore";

/**
 * Message moderation.
 *
 * An English-only profanity filter would be worse than useless for this app's
 * likely audience, so Arabic and Arabizi (Latin-script Arabic with digit
 * substitutions) are covered too.
 */
const PROFANITY: RegExp[] = [
  // English
  /\b(f+u+c+k+|sh[i1!]t+|b[i1!]tch|c+u+n+t+|a+s+s+h+o+l+e+|d[i1!]ck+|wh[o0]re)\b/i,
  /\b(n[i1!]gg+[ae]r?|f[a4]gg?[o0]t)\b/i,
  // Arabic
  /(كس امك|كسمك|شرموط|شرموطة|عرص|منيك|زبي|خول|قحبة|لعن(ة)? ?(ابوك|امك))/,
  // Arabizi — Latin-script Arabic, digits standing in for letters
  /\b(kos ?om+ak|kosomak|kss?omak|5ara|5ra|sharmot[ae]?|3ars|man[iy]ak|zbi|khawal|2a7ba)\b/i,
];

/** Contact details are stripped so nobody can move a minor off-platform. */
const PII: RegExp[] = [
  /[\w.+-]+@[\w-]+\.[\w.]{2,}/,                       // email
  /(\+?\d[\d\s().-]{7,}\d)/,                          // phone
  /\b(snap|snapchat|insta|instagram|tiktok|whatsapp|telegram|discord|wa\.me)\b/i,
];

const URLS = /(https?:\/\/|www\.)\S+/i;

export interface ModerationVerdict {
  flagged: boolean;
  reason: string | null;
  clean: string;
}

export function moderate(body: string, stripLinks: boolean): ModerationVerdict {
  for (const re of PROFANITY) {
    if (re.test(body)) {
      return { flagged: true, reason: "profanity", clean: "⚠︎" };
    }
  }
  for (const re of PII) {
    if (re.test(body)) {
      return { flagged: true, reason: "pii", clean: "⚠︎" };
    }
  }
  if (stripLinks && URLS.test(body)) {
    return { flagged: true, reason: "link", clean: body.replace(URLS, "[link]") };
  }
  return { flagged: false, reason: null, clean: body };
}

async function handle(
  path: { chatId?: string; gameId: string; msgId: string },
  data: FirebaseFirestore.DocumentData,
  ref: FirebaseFirestore.DocumentReference,
  stripLinks: boolean
): Promise<void> {
  const body = String(data.body ?? "");
  if (data.type === "emote" || data.type === "quick") return;

  const verdict = moderate(body, stripLinks);
  if (!verdict.flagged) return;

  await ref.update({ flagged: true, body: verdict.clean });
  await getFirestore().collection("moderation").add({
    kind: "message",
    reason: verdict.reason,
    from: data.from ?? null,
    original: body,
    path: ref.path,
    at: new Date(),
  });
}

export const moderateMessage = onDocumentCreated(
  "chats/{chatId}/messages/{msgId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    // Friends may share links with each other; strangers may not.
    await handle(
      { gameId: "", msgId: event.params.msgId as string },
      snap.data(),
      snap.ref,
      false
    );
  }
);

export const moderateGameMessage = onDocumentCreated(
  "games/{gameId}/chat/{msgId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    await handle(
      {
        gameId: event.params.gameId as string,
        msgId: event.params.msgId as string,
      },
      snap.data(),
      snap.ref,
      true
    );
  }
);
