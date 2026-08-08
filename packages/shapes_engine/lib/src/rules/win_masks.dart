import 'bits.dart';

/// The eight tic-tac-toe lines, each stored in a fixed order.
///
/// The stored ordering is arbitrary because both ascending *and* descending
/// patterns are generated for every line — reversing a line turns one into the
/// other, so the generated set is direction-agnostic.
const List<List<int>> kLines = [
  [0, 1, 2], [3, 4, 5], [6, 7, 8], // rows,    left  -> right
  [0, 3, 6], [1, 4, 7], [2, 5, 8], // columns, top   -> bottom
  [0, 4, 8], // main diagonal, TL -> BR
  [2, 4, 6], // anti diagonal, TR -> BL
];

/// How a win pattern was formed. Drives the label shown on the win screen.
enum WinKind {
  /// Three same-size pieces along a line.
  sameSize,

  /// small -> medium -> large (or the reverse) along a line.
  ordered,

  /// All three sizes nested in one cell.
  concentric,
}

/// One of the 49 ways to win.
class WinPattern {
  const WinPattern(this.id, this.mask, this.kind, this.slots, {this.line});

  final int id;
  final int mask;
  final WinKind kind;

  /// The three slot indices, in presentation order (used by the win animation).
  final List<int> slots;

  /// Index into [kLines] for line-based patterns; null for concentric.
  final int? line;

  List<int> get cells => slots.map(cellOfSlot).toList(growable: false);

  @override
  String toString() => 'WinPattern($id, $kind, $slots)';
}

List<WinPattern>? _patterns;
List<int>? _masks;
List<List<WinPattern>>? _through;
List<List<int>>? _throughMasks;

void _build() {
  final patterns = <WinPattern>[];
  int bit(int cell, int size) => 1 << slotOf(cell, size);

  // W1 -- same size along a line: 8 lines x 3 sizes = 24
  for (var li = 0; li < kLines.length; li++) {
    final l = kLines[li];
    for (var s = 0; s < kSizeCount; s++) {
      final slots = [slotOf(l[0], s), slotOf(l[1], s), slotOf(l[2], s)];
      patterns.add(WinPattern(
        patterns.length,
        bit(l[0], s) | bit(l[1], s) | bit(l[2], s),
        WinKind.sameSize,
        slots,
        line: li,
      ));
    }
  }

  // W2 -- ascending / descending along a line: 8 lines x 2 directions = 16
  for (var li = 0; li < kLines.length; li++) {
    final l = kLines[li];
    final asc = [slotOf(l[0], 0), slotOf(l[1], 1), slotOf(l[2], 2)];
    patterns.add(WinPattern(
      patterns.length,
      bit(l[0], 0) | bit(l[1], 1) | bit(l[2], 2),
      WinKind.ordered,
      asc,
      line: li,
    ));
    final desc = [slotOf(l[0], 2), slotOf(l[1], 1), slotOf(l[2], 0)];
    patterns.add(WinPattern(
      patterns.length,
      bit(l[0], 2) | bit(l[1], 1) | bit(l[2], 0),
      WinKind.ordered,
      desc,
      line: li,
    ));
  }

  // W3 -- concentric in one cell: 9
  for (var c = 0; c < kCellCount; c++) {
    patterns.add(WinPattern(
      patterns.length,
      kCellMask[c],
      WinKind.concentric,
      [slotOf(c, 0), slotOf(c, 1), slotOf(c, 2)],
    ));
  }

  _patterns = List.unmodifiable(patterns);
  _masks = List.unmodifiable(patterns.map((p) => p.mask));

  final through = List.generate(kSlotCount, (_) => <WinPattern>[]);
  for (final p in patterns) {
    for (final slot in p.slots) {
      through[slot].add(p);
    }
  }
  _through = List.unmodifiable(through.map(List<WinPattern>.unmodifiable));
  _throughMasks = List.unmodifiable(
    through.map((ps) => List<int>.unmodifiable(ps.map((p) => p.mask))),
  );
}

/// All 49 win patterns: 24 same-size + 16 ordered + 9 concentric.
List<WinPattern> get kWinPatterns {
  if (_patterns == null) _build();
  return _patterns!;
}

/// Just the masks, for the hot loop.
List<int> get kWinMasks {
  if (_masks == null) _build();
  return _masks!;
}

/// `masksThrough[slot]` -> every pattern containing that slot.
/// Maximum length is 7 (the centre cell's medium slot).
List<List<WinPattern>> get kPatternsThrough {
  if (_through == null) _build();
  return _through!;
}

List<List<int>> get kMasksThrough {
  if (_throughMasks == null) _build();
  return _throughMasks!;
}

/// Does this occupancy mask contain any complete win pattern?
bool isWin(int occ) {
  final masks = kWinMasks;
  for (var i = 0; i < masks.length; i++) {
    final m = masks[i];
    if (occ & m == m) return true;
  }
  return false;
}

/// Win check restricted to patterns touching [slot].
///
/// Correct only when [occ] already includes [slot] and the position had no
/// win before that bit was set — which is exactly the situation after
/// applying a move to a live game.
bool isWinThrough(int occ, int slot) {
  final masks = kMasksThrough[slot];
  for (var i = 0; i < masks.length; i++) {
    final m = masks[i];
    if (occ & m == m) return true;
  }
  return false;
}

/// Every pattern completed by [occ]. Usually one; a single placement can
/// close more than one (e.g. a same-size row and a concentric cell at once).
List<WinPattern> completedPatterns(int occ) {
  final out = <WinPattern>[];
  for (final p in kWinPatterns) {
    if (occ & p.mask == p.mask) out.add(p);
  }
  return out;
}
