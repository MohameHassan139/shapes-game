/// Bit helpers for the 27-slot board representation.
///
/// The board is 9 cells x 3 sizes = 27 slots. `slot = cell * 3 + size`.
/// The highest bit index is 26, which fits inside a signed 32-bit integer, so
/// every bitwise operation here behaves identically on native and on the web
/// (where Dart ints are doubles and bitwise ops run in 32-bit space).
library;

/// All 27 slot bits set.
const int kFullBoard = 0x7FFFFFF;

const int kSlotCount = 27;
const int kCellCount = 9;
const int kSizeCount = 3;
const int kPiecesPerSize = 3;

/// `slot` index for a (cell, size) pair.
int slotOf(int cell, int size) => cell * 3 + size;

int cellOfSlot(int slot) => slot ~/ 3;

int sizeOfSlot(int slot) => slot % 3;

/// Bits of all slots of one size: {size, 3+size, 6+size, ... 24+size}.
const List<int> kSizeMask = [
  0x1249249, // small  — bits 0,3,6,9,12,15,18,21,24
  0x2492492, // medium — bits 1,4,7,...,25
  0x4924924, // large  — bits 2,5,8,...,26
];

/// Bits of all three slots of one cell.
const List<int> kCellMask = [
  0x0000007, 0x0000038, 0x00001C0,
  0x0000E00, 0x0007000, 0x0038000,
  0x01C0000, 0x0E00000, 0x7000000,
];

/// Population count for a 27-bit mask.
int popcount(int x) {
  x = x - ((x >> 1) & 0x55555555);
  x = (x & 0x33333333) + ((x >> 2) & 0x33333333);
  x = (x + (x >> 4)) & 0x0F0F0F0F;
  return ((x * 0x01010101) >> 24) & 0x3F;
}

const int _kDeBruijn = 0x077CB531;

const List<int> _kDeBruijnTable = [
  0, 1, 28, 2, 29, 14, 24, 3, 30, 22, 20, 15, 25, 17, 4, 8, //
  31, 27, 13, 23, 21, 19, 16, 7, 26, 12, 18, 6, 11, 5, 10, 9,
];

/// Index of the lowest set bit. Undefined for 0.
///
/// The `& 0xFFFFFFFF` truncation is required: on native, Dart ints are 64-bit
/// and the de Bruijn product would not wrap the way the algorithm assumes.
/// The product peaks at 2^26 * 0x077CB531 which stays under 2^53, so this is
/// also exact under dart2js.
int trailingZeros(int x) =>
    _kDeBruijnTable[(((x & -x) * _kDeBruijn) & 0xFFFFFFFF) >> 27];

/// Iterate set bit indices of a mask, lowest first.
Iterable<int> setBits(int mask) sync* {
  var m = mask;
  while (m != 0) {
    yield trailingZeros(m);
    m &= m - 1;
  }
}
