import { getFirestore } from "firebase-admin/firestore";

/**
 * Glicko-2, not Elo.
 *
 * Elo takes ~50 games to place a new player; Glicko-2's rating deviation gets
 * there in ~10, and it handles the long gaps between sessions that a casual
 * mobile game produces.
 */

const TAU = 0.5;
const SCALE = 173.7178;
const DEFAULT_RATING = 1200;
const DEFAULT_RD = 350;
const DEFAULT_VOL = 0.06;

export interface Glicko {
  rating: number;
  rd: number;
  vol: number;
}

interface Opponent {
  glicko: Glicko;
  /** 1 win, 0.5 draw, 0 loss. */
  score: number;
}

const g = (phi: number) => 1 / Math.sqrt(1 + (3 * phi * phi) / (Math.PI * Math.PI));

const E = (mu: number, muJ: number, phiJ: number) =>
  1 / (1 + Math.exp(-g(phiJ) * (mu - muJ)));

export function updateGlicko(player: Glicko, opponents: Opponent[]): Glicko {
  if (opponents.length === 0) {
    // No games in the period: only uncertainty grows.
    const phi = player.rd / SCALE;
    const phiStar = Math.sqrt(phi * phi + player.vol * player.vol);
    return { ...player, rd: Math.min(phiStar * SCALE, DEFAULT_RD) };
  }

  const mu = (player.rating - DEFAULT_RATING) / SCALE;
  const phi = player.rd / SCALE;

  let vInv = 0;
  let delta = 0;
  for (const o of opponents) {
    const muJ = (o.glicko.rating - DEFAULT_RATING) / SCALE;
    const phiJ = o.glicko.rd / SCALE;
    const gPhi = g(phiJ);
    const e = E(mu, muJ, phiJ);
    vInv += gPhi * gPhi * e * (1 - e);
    delta += gPhi * (o.score - e);
  }
  const v = 1 / vInv;
  const deltaV = delta * v;

  // Illinois algorithm for the new volatility.
  const a = Math.log(player.vol * player.vol);
  const f = (x: number) => {
    const ex = Math.exp(x);
    const num = ex * (deltaV * deltaV - phi * phi - v - ex);
    const den = 2 * Math.pow(phi * phi + v + ex, 2);
    return num / den - (x - a) / (TAU * TAU);
  };

  let A = a;
  let B: number;
  if (deltaV * deltaV > phi * phi + v) {
    B = Math.log(deltaV * deltaV - phi * phi - v);
  } else {
    let k = 1;
    while (f(a - k * TAU) < 0 && k < 100) k++;
    B = a - k * TAU;
  }

  let fA = f(A);
  let fB = f(B);
  let guard = 0;
  while (Math.abs(B - A) > 1e-6 && guard++ < 100) {
    const C = A + ((A - B) * fA) / (fB - fA);
    const fC = f(C);
    if (fC * fB <= 0) {
      A = B;
      fA = fB;
    } else {
      fA /= 2;
    }
    B = C;
    fB = fC;
  }

  const newVol = Math.exp(A / 2);
  const phiStar = Math.sqrt(phi * phi + newVol * newVol);
  const newPhi = 1 / Math.sqrt(1 / (phiStar * phiStar) + 1 / v);
  const newMu = mu + newPhi * newPhi * delta;

  return {
    rating: Math.round(newMu * SCALE + DEFAULT_RATING),
    rd: Math.max(30, Math.min(newPhi * SCALE, DEFAULT_RD)),
    vol: newVol,
  };
}

/**
 * Applies a finished game to every human seat.
 *
 * 3- and 4-player results are decomposed into pairwise outcomes: the winner
 * beats each other seat, and the non-winners draw with each other. That keeps
 * a single rating system meaningful across all three player counts.
 */
export async function updateRatings(
  seats: any[],
  winnerSeat: number
): Promise<void> {
  const db = getFirestore();
  const humans = seats.filter((s) => s?.uid && !s.isBot);
  if (humans.length < 2) return;

  const snaps = await Promise.all(
    humans.map((s) => db.doc(`users/${s.uid}`).get())
  );

  const current = new Map<string, Glicko>();
  humans.forEach((s, i) => {
    const r = snaps[i].data()?.rating ?? {};
    current.set(s.uid, {
      rating: Number(r.ranked ?? DEFAULT_RATING),
      rd: Number(r.rd ?? DEFAULT_RD),
      vol: Number(r.vol ?? DEFAULT_VOL),
    });
  });

  const batch = db.batch();
  for (const seat of humans) {
    const me = current.get(seat.uid)!;
    const opponents: Opponent[] = humans
      .filter((o) => o.uid !== seat.uid)
      .map((o) => ({
        glicko: current.get(o.uid)!,
        score:
          seat.seat === winnerSeat ? 1 : o.seat === winnerSeat ? 0 : 0.5,
      }));

    const next = updateGlicko(me, opponents);
    batch.set(
      db.doc(`users/${seat.uid}`),
      { rating: { ranked: next.rating, rd: next.rd, vol: next.vol } },
      { merge: true }
    );
  }
  await batch.commit();
}
