import { initializeApp } from "firebase-admin/app";

initializeApp();

// Presence is written straight to users/{uid}.presence by the client now, so
// there is no Realtime Database to mirror from. See PresenceRepository.
export { onMoveWritten } from "./game/onMoveWritten";
export { submitMove } from "./game/submitMove";
export { onGameFinished } from "./game/onGameFinished";
export { sweepTurnTimeouts, sweepStale } from "./game/sweepers";
export { runMatchmaker } from "./match/matchmaker";
export { moderateMessage, moderateGameMessage } from "./social/moderation";
export { onFriendRequestCreated } from "./social/notifications";
