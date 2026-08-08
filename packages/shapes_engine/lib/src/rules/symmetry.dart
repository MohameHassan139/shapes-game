import 'bits.dart';

/// The dihedral group D4 acting on the 3x3 grid.
///
/// Valid for this game because the 49-pattern set is closed under D4: rows map
/// to columns, diagonals map to diagonals, and reflections swap ascending with
/// descending — and both orderings are in the set. The size dimension is
/// untouched, so slot transforms act only on the cell component.
abstract final class Symmetry {
  /// Cell permutations for the eight transforms, indexed
  /// [identity, rot90, rot180, rot270, flipH, flipV, transpose, antiTranspose].
  static const List<List<int>> cellMaps = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8], // identity
    [6, 3, 0, 7, 4, 1, 8, 5, 2], // rotate 90 CW
    [8, 7, 6, 5, 4, 3, 2, 1, 0], // rotate 180
    [2, 5, 8, 1, 4, 7, 0, 3, 6], // rotate 270 CW
    [2, 1, 0, 5, 4, 3, 8, 7, 6], // mirror horizontally
    [6, 7, 8, 3, 4, 5, 0, 1, 2], // mirror vertically
    [0, 3, 6, 1, 4, 7, 2, 5, 8], // transpose (main diagonal)
    [8, 5, 2, 7, 4, 1, 6, 3, 0], // anti-transpose
  ];

  static const int count = 8;

  /// Precomputed slot permutations, derived from [cellMaps].
  static final List<List<int>> slotMaps = List.unmodifiable(
    cellMaps.map((cm) => List<int>.unmodifiable(
          List.generate(kSlotCount, (slot) {
            final cell = cellOfSlot(slot);
            final size = sizeOfSlot(slot);
            return slotOf(cm[cell], size);
          }),
        )),
  );

  /// Applies transform [t] to an occupancy mask.
  static int transform(int occ, int t) {
    final map = slotMaps[t];
    var out = 0;
    var m = occ;
    while (m != 0) {
      final slot = trailingZeros(m);
      m &= m - 1;
      out |= 1 << map[slot];
    }
    return out;
  }

  /// Canonical form of a set of per-seat occupancy masks under D4.
  ///
  /// All seats must be transformed together — transforming them independently
  /// would produce positions that are not actually equivalent.
  static List<int> canonical(List<int> occupancy) {
    List<int>? best;
    for (var t = 0; t < count; t++) {
      final cand = List<int>.generate(
        occupancy.length,
        (i) => transform(occupancy[i], t),
        growable: false,
      );
      if (best == null || _less(cand, best)) best = cand;
    }
    return best!;
  }

  static bool _less(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }
}
