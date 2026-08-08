/**
 * GENERATED — do not edit by hand.
 *
 * Mirror of `packages/shapes_engine/lib/src/rules/win_masks.dart`.
 * Regenerate with `dart run tool/gen_ts_masks.dart` from the repo root; CI
 * fails if the regenerated file differs from what is committed. That check is
 * the cheapest insurance against the worst bug in the system: the client and
 * the server disagreeing about whether a move won.
 */

export const SLOT_COUNT = 27;
export const CELL_COUNT = 9;
export const SIZE_COUNT = 3;
export const PIECES_PER_SIZE = 3;
export const FULL_BOARD = 0x7ffffff;

export type WinKind = "sameSize" | "ordered" | "concentric";

export interface WinPattern {
  id: number;
  mask: number;
  kind: WinKind;
  slots: number[];
}

/** The eight lines, in the same fixed order as the Dart engine. */
export const LINES: number[][] = [
  [0, 1, 2], [3, 4, 5], [6, 7, 8],
  [0, 3, 6], [1, 4, 7], [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

export const slotOf = (cell: number, size: number): number => cell * 3 + size;
export const cellOfSlot = (slot: number): number => Math.floor(slot / 3);
export const sizeOfSlot = (slot: number): number => slot % 3;

/** Bits of every slot of one size. */
export const SIZE_MASK: number[] = [0x1249249, 0x2492492, 0x4924924];

/** Bits of the three slots of one cell. */
export const CELL_MASK: number[] = Array.from(
  { length: CELL_COUNT },
  (_, c) => 7 << (3 * c)
);

function build(): WinPattern[] {
  const out: WinPattern[] = [];
  const bit = (cell: number, size: number) => 1 << slotOf(cell, size);

  // W1 — same size along a line: 8 x 3 = 24
  for (const l of LINES) {
    for (let s = 0; s < SIZE_COUNT; s++) {
      out.push({
        id: out.length,
        mask: bit(l[0], s) | bit(l[1], s) | bit(l[2], s),
        kind: "sameSize",
        slots: [slotOf(l[0], s), slotOf(l[1], s), slotOf(l[2], s)],
      });
    }
  }

  // W2 — ascending / descending along a line: 8 x 2 = 16
  for (const l of LINES) {
    out.push({
      id: out.length,
      mask: bit(l[0], 0) | bit(l[1], 1) | bit(l[2], 2),
      kind: "ordered",
      slots: [slotOf(l[0], 0), slotOf(l[1], 1), slotOf(l[2], 2)],
    });
    out.push({
      id: out.length,
      mask: bit(l[0], 2) | bit(l[1], 1) | bit(l[2], 0),
      kind: "ordered",
      slots: [slotOf(l[0], 2), slotOf(l[1], 1), slotOf(l[2], 0)],
    });
  }

  // W3 — concentric in one cell: 9
  for (let c = 0; c < CELL_COUNT; c++) {
    out.push({
      id: out.length,
      mask: CELL_MASK[c],
      kind: "concentric",
      slots: [slotOf(c, 0), slotOf(c, 1), slotOf(c, 2)],
    });
  }

  return out;
}

export const WIN_PATTERNS: WinPattern[] = build();
export const WIN_MASKS: number[] = WIN_PATTERNS.map((p) => p.mask);

/** patternsThrough[slot] — at most 13 (the centre cell's medium slot). */
export const PATTERNS_THROUGH: WinPattern[][] = (() => {
  const out: WinPattern[][] = Array.from({ length: SLOT_COUNT }, () => []);
  for (const p of WIN_PATTERNS) {
    for (const s of p.slots) out[s].push(p);
  }
  return out;
})();

export function popcount(x: number): number {
  x = x - ((x >> 1) & 0x55555555);
  x = (x & 0x33333333) + ((x >> 2) & 0x33333333);
  x = (x + (x >> 4)) & 0x0f0f0f0f;
  return ((x * 0x01010101) >> 24) & 0x3f;
}
