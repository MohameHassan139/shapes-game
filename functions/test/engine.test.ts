import * as fs from "fs";
import * as path from "path";

import { PIECES_PER_SIZE, SIZE_COUNT, WIN_PATTERNS } from "../src/engine/masks";
import {
  EngineState,
  GameConfig,
  apply,
  legalityError,
  parseConfig,
} from "../src/engine/rules";

/**
 * Replays the SAME fixture the Dart engine replays.
 *
 * This is the guard against the client and the server disagreeing about
 * whether a move won — the worst class of bug in the system, because it is
 * invisible until a player is wrongly told they lost.
 */

interface Vector {
  id: string;
  config: any;
  board: Record<string, number>;
  turn: number;
  moveCount: number;
  slot: number;
  expected: {
    error: string | null;
    turn?: number;
    moveCount?: number;
    board?: Record<string, number>;
    result?: { type: string; seat?: number; patternIds?: number[] } | null;
  };
}

const fixturePath = path.join(
  __dirname,
  "..",
  "..",
  "test",
  "fixtures",
  "rule_vectors.json"
);

function stateFrom(v: Vector): EngineState {
  const config: GameConfig = parseConfig(v.config);
  const occupancy = new Array<number>(config.playerCount).fill(0);
  const remaining = Array.from({ length: config.playerCount }, () =>
    new Array<number>(SIZE_COUNT).fill(PIECES_PER_SIZE)
  );
  for (const [slotKey, seat] of Object.entries(v.board)) {
    const slot = Number(slotKey);
    occupancy[seat] |= 1 << slot;
    remaining[seat][slot % 3]--;
  }
  return {
    config,
    occupancy,
    remaining,
    turn: v.turn,
    moveCount: v.moveCount,
    result: null,
  };
}

function boardOf(s: EngineState): Record<string, number> {
  const board: Record<string, number> = {};
  s.occupancy.forEach((occ, seat) => {
    for (let slot = 0; slot < 27; slot++) {
      if ((occ >> slot) & 1) board[String(slot)] = seat;
    }
  });
  return board;
}

describe("mask table", () => {
  it("has exactly 49 patterns split 24 / 16 / 9", () => {
    expect(WIN_PATTERNS).toHaveLength(49);
    expect(WIN_PATTERNS.filter((p) => p.kind === "sameSize")).toHaveLength(24);
    expect(WIN_PATTERNS.filter((p) => p.kind === "ordered")).toHaveLength(16);
    expect(WIN_PATTERNS.filter((p) => p.kind === "concentric")).toHaveLength(9);
  });

  it("gives every pattern exactly three distinct slots", () => {
    for (const p of WIN_PATTERNS) {
      expect(new Set(p.slots).size).toBe(3);
      expect(p.slots.every((s) => s >= 0 && s < 27)).toBe(true);
    }
    expect(new Set(WIN_PATTERNS.map((p) => p.mask)).size).toBe(49);
  });
});

describe("shared rule vectors", () => {
  const raw = JSON.parse(fs.readFileSync(fixturePath, "utf8"));
  const vectors: Vector[] = raw.vectors;

  it("fixture is present and covers all 49 patterns", () => {
    expect(raw.patternCount).toBe(49);
    expect(vectors.length).toBeGreaterThan(500);
  });

  it("matches the Dart engine on every vector", () => {
    for (const v of vectors) {
      const state = stateFrom(v);

      const err = legalityError(state, v.slot);
      expect([v.id, err]).toEqual([v.id, v.expected.error]);
      if (v.expected.error !== null) continue;

      const after = apply(state, v.slot);
      expect([v.id, after.turn]).toEqual([v.id, v.expected.turn]);
      expect([v.id, after.moveCount]).toEqual([v.id, v.expected.moveCount]);
      expect([v.id, boardOf(after)]).toEqual([v.id, v.expected.board]);

      const expectedResult = v.expected.result ?? null;
      if (expectedResult === null) {
        expect([v.id, after.result]).toEqual([v.id, null]);
      } else {
        const actual = after.result;
        expect(actual).not.toBeNull();
        expect([v.id, actual!.type]).toEqual([v.id, expectedResult.type]);
        if (actual !== null && actual.type === "win") {
          expect([v.id, actual.seat]).toEqual([v.id, expectedResult.seat]);
          expect([v.id, [...actual.patternIds].sort((a, b) => a - b)]).toEqual([
            v.id,
            [...(expectedResult.patternIds ?? [])].sort((a, b) => a - b),
          ]);
        }
      }
    }
  });
});
