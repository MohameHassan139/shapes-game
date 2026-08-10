/**
 * The server-side half of the rules engine.
 *
 * Hand-written but deliberately tiny, and validated against the same
 * `test/fixtures/rule_vectors.json` the Dart suite uses, so the two engines
 * cannot drift.
 */

import {
  CELL_COUNT,
  FULL_BOARD,
  PATTERNS_THROUGH,
  PIECES_PER_SIZE,
  SIZE_COUNT,
  SIZE_MASK,
  SLOT_COUNT,
  WIN_PATTERNS,
  WinKind,
  popcount,
} from "./masks";

export interface WinConditions {
  sameSize: boolean;
  ordered: boolean;
  concentric: boolean;
}

export interface GameConfig {
  playerCount: number;
  conditions: WinConditions;
  teams: boolean;
}

export interface EngineState {
  config: GameConfig;
  /** occupancy[seat] is a 27-bit mask. */
  occupancy: number[];
  /** remaining[seat][size] in 0..3. */
  remaining: number[][];
  turn: number;
  moveCount: number;
  result: GameResult | null;
}

export type GameResult =
  | { type: "win"; seat: number; patternIds: number[] }
  | { type: "draw" }
  | { type: "forfeit"; seat: number; winnerSeat: number | null; reason: string };

export const DEFAULT_CONDITIONS: WinConditions = {
  sameSize: true,
  ordered: true,
  concentric: true,
};

function allows(c: WinConditions, kind: WinKind): boolean {
  return kind === "sameSize" ? c.sameSize
    : kind === "ordered" ? c.ordered
    : c.concentric;
}

export function parseConfig(raw: any): GameConfig {
  const conditions = raw?.conditions ?? {};
  return {
    playerCount: Number(raw?.playerCount ?? 2),
    conditions: {
      sameSize: conditions.sameSize !== false,
      ordered: conditions.ordered !== false,
      concentric: conditions.concentric !== false,
    },
    teams: raw?.teams === true,
  };
}

/** Rebuilds state from a Firestore game document. */
export function fromDoc(doc: any): EngineState {
  const config = parseConfig(doc?.config);
  const occupancy = new Array<number>(config.playerCount).fill(0);
  const board = doc?.board ?? {};

  for (const key of Object.keys(board)) {
    const slot = Number(key);
    const seat = Number(board[key]);
    if (!Number.isInteger(slot) || slot < 0 || slot >= SLOT_COUNT) {
      throw new Error(`slot out of range: ${key}`);
    }
    if (!Number.isInteger(seat) || seat < 0 || seat >= config.playerCount) {
      throw new Error(`seat out of range: ${seat}`);
    }
    if (occupancy[seat] & (1 << slot)) throw new Error("duplicate slot");
    occupancy[seat] |= 1 << slot;
  }

  // Derive `remaining` from the board rather than trusting the document —
  // that is the whole point of recomputing server-side.
  const remaining = occupancy.map((occ) =>
    Array.from(
      { length: SIZE_COUNT },
      (_, size) => PIECES_PER_SIZE - popcount(occ & SIZE_MASK[size])
    )
  );

  return {
    config,
    occupancy,
    remaining,
    turn: Number(doc?.turn ?? 0),
    moveCount: Number(doc?.moveCount ?? 0),
    result: doc?.result ?? null,
  };
}

export function initial(config: GameConfig): EngineState {
  return {
    config,
    occupancy: new Array(config.playerCount).fill(0),
    remaining: Array.from({ length: config.playerCount }, () =>
      new Array(SIZE_COUNT).fill(PIECES_PER_SIZE)
    ),
    turn: 0,
    moveCount: 0,
    result: null,
  };
}

export function allOccupied(s: EngineState): number {
  return s.occupancy.reduce((a, b) => a | b, 0);
}

function alliesOf(config: GameConfig, seat: number): number[] {
  if (!config.teams || config.playerCount !== 4) return [seat];
  return seat % 2 === 0 ? [0, 2] : [1, 3];
}

export function winOccupancy(s: EngineState, seat: number): number {
  return alliesOf(s.config, seat).reduce((m, a) => m | s.occupancy[a], 0);
}

/** Null when legal, otherwise a short machine-readable reason. */
export function legalityError(s: EngineState, slot: number): string | null {
  if (s.result) return "game-over";
  if (!Number.isInteger(slot) || slot < 0 || slot >= SLOT_COUNT) {
    return "bad-slot";
  }
  const cell = Math.floor(slot / 3);
  if (cell < 0 || cell >= CELL_COUNT) return "bad-cell";
  if ((allOccupied(s) >> slot) & 1) return "slot-taken";
  if (s.remaining[s.turn][slot % 3] <= 0) return "no-pieces";
  return null;
}

function seatCanMove(s: EngineState, seat: number, occupied: number): boolean {
  const empty = ~occupied & FULL_BOARD;
  if (empty === 0) return false;
  for (let size = 0; size < SIZE_COUNT; size++) {
    if (s.remaining[seat][size] > 0 && (empty & SIZE_MASK[size]) !== 0) {
      return true;
    }
  }
  return false;
}

/** Next seat able to move, or -1 when nobody can. */
function nextSeat(s: EngineState, from: number, occupied: number): number {
  for (let step = 1; step <= s.config.playerCount; step++) {
    const seat = (from + step) % s.config.playerCount;
    if (seatCanMove(s, seat, occupied)) return seat;
  }
  return -1;
}

/** Applies a move. Throws on an illegal one — that is the point. */
export function apply(s: EngineState, slot: number): EngineState {
  const err = legalityError(s, slot);
  if (err) throw new Error(err);

  const seat = s.turn;
  const occupancy = s.occupancy.slice();
  occupancy[seat] |= 1 << slot;

  const remaining = s.remaining.map((row, i) =>
    i === seat
      ? row.map((v, size) => (size === slot % 3 ? v - 1 : v))
      : row.slice()
  );

  const next: EngineState = {
    ...s,
    occupancy,
    remaining,
    moveCount: s.moveCount + 1,
    result: null,
  };

  // Win check for the mover only — every pattern is single colour, so a
  // placement can never complete a win for anyone else.
  const mine = winOccupancy(next, seat);
  const through = PATTERNS_THROUGH[slot].filter((p) =>
    allows(s.config.conditions, p.kind)
  );
  const won = through.some((p) => (mine & p.mask) === p.mask);

  if (won) {
    next.result = {
      type: "win",
      seat,
      patternIds: WIN_PATTERNS.filter(
        (p) => allows(s.config.conditions, p.kind) && (mine & p.mask) === p.mask
      ).map((p) => p.id),
    };
    next.turn = seat;
    return next;
  }

  const occupied = allOccupied(next);
  const following = nextSeat(next, seat, occupied);
  if (following < 0) {
    next.result = { type: "draw" };
    next.turn = seat;
  } else {
    next.turn = following;
  }
  return next;
}

/** Recomputes a game from its move list. Used to settle disputes. */
export function replay(config: GameConfig, slots: number[]): EngineState {
  let s = initial(config);
  for (const slot of slots) s = apply(s, slot);
  return s;
}

export function toDocUpdate(s: EngineState): Record<string, unknown> {
  const board: Record<string, number> = {};
  s.occupancy.forEach((occ, seat) => {
    for (let slot = 0; slot < SLOT_COUNT; slot++) {
      if ((occ >> slot) & 1) board[String(slot)] = seat;
    }
  });
  // `remaining` is intentionally not written: Firestore rejects arrays of
  // arrays ("Nested arrays are not allowed"), and fromDoc derives the counts
  // from the board, so persisting them would only add a field that can drift.
  return {
    board,
    turn: s.turn,
    moveCount: s.moveCount,
    result: s.result,
  };
}
