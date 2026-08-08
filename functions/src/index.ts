import { initializeApp } from "firebase-admin/app";

initializeApp();

export { mirrorPresence } from "./social/presenceMirror";
export { onMoveWritten } from "./game/onMoveWritten";
export { submitMove } from "./game/submitMove";
export { onGameFinished } from "./game/onGameFinished";
export { sweepTurnTimeouts, sweepStale } from "./game/sweepers";
export { runMatchmaker } from "./match/matchmaker";
export { moderateMessage, moderateGameMessage } from "./social/moderation";
export { onFriendRequestCreated } from "./social/notifications";
