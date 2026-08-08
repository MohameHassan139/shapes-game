import 'package:meta/meta.dart';

import '../rules/bits.dart';
import 'piece_size.dart';

/// A single placement: one piece of one size into one cell.
@immutable
class Move {
  const Move(this.cell, this.size);

  Move.fromSlot(int slot)
      : cell = slot ~/ 3,
        size = PieceSize.values[slot % 3];

  final int cell;
  final PieceSize size;

  int get slot => slotOf(cell, size.index);

  int get row => cell ~/ 3;
  int get col => cell % 3;

  @override
  bool operator ==(Object other) =>
      other is Move && other.cell == cell && other.size == size;

  @override
  int get hashCode => slot;

  @override
  String toString() => 'Move(r${row + 1}c${col + 1}, ${size.name})';
}
