import 'package:shapes_engine/shapes_engine.dart';
import 'package:test/test.dart';

void main() {
  group('win masks', () {
    test('exactly 49 patterns, each with 3 bits, all distinct', () {
      expect(kWinPatterns, hasLength(49));
      for (final p in kWinPatterns) {
        expect(popcount(p.mask), 3, reason: '$p');
        expect(p.mask & ~kFullBoard, 0, reason: 'bits outside board: $p');
        expect(p.slots, hasLength(3));
      }
      expect(kWinMasks.toSet(), hasLength(49), reason: 'masks must be distinct');
    });

    test('family counts are 24 / 16 / 9', () {
      expect(kWinPatterns.where((p) => p.kind == WinKind.sameSize), hasLength(24));
      expect(kWinPatterns.where((p) => p.kind == WinKind.ordered), hasLength(16));
      expect(
          kWinPatterns.where((p) => p.kind == WinKind.concentric), hasLength(9));
    });

    test('pattern ids match their index', () {
      for (var i = 0; i < kWinPatterns.length; i++) {
        expect(kWinPatterns[i].id, i);
      }
    });

    test('slots agree with the mask', () {
      for (final p in kWinPatterns) {
        var m = 0;
        for (final s in p.slots) {
          m |= 1 << s;
        }
        expect(m, p.mask, reason: '$p');
      }
    });

    test('masksThrough covers every pattern exactly where it belongs', () {
      for (var slot = 0; slot < kSlotCount; slot++) {
        for (final p in kWinPatterns) {
          final contains = (p.mask >> slot) & 1 == 1;
          expect(kPatternsThrough[slot].contains(p), contains,
              reason: 'slot $slot, $p');
        }
      }
    });

    test('slot participation table', () {
      // The centre medium slot is the single most valuable square: it is the
      // middle of all four lines, and the middle of an ordered line is always
      // the medium. 4 same-size + 8 ordered + 1 concentric = 13.
      expect(kPatternsThrough[slotOf(4, 1)], hasLength(13));
      expect(kPatternsThrough[slotOf(4, 0)], hasLength(5));
      expect(kPatternsThrough[slotOf(4, 2)], hasLength(5));

      for (final corner in [0, 2, 6, 8]) {
        expect(kPatternsThrough[slotOf(corner, 0)], hasLength(7));
        expect(kPatternsThrough[slotOf(corner, 1)], hasLength(4));
        expect(kPatternsThrough[slotOf(corner, 2)], hasLength(7));
      }
      for (final edge in [1, 3, 5, 7]) {
        expect(kPatternsThrough[slotOf(edge, 0)], hasLength(4));
        expect(kPatternsThrough[slotOf(edge, 1)], hasLength(5));
        expect(kPatternsThrough[slotOf(edge, 2)], hasLength(4));
      }

      final counts = [
        for (var s = 0; s < kSlotCount; s++) kPatternsThrough[s].length,
      ];
      expect(counts.reduce((a, b) => a > b ? a : b), 13);
      // Every pattern has 3 slots, so the participations must total 49 * 3.
      expect(counts.reduce((a, b) => a + b), 49 * 3);
    });

    test('every mask is a win, and every 2-of-3 subset is not', () {
      for (final p in kWinPatterns) {
        expect(isWin(p.mask), isTrue, reason: '$p');
        for (final s in p.slots) {
          expect(isWin(p.mask & ~(1 << s)), isFalse,
              reason: 'incomplete $p without slot $s');
        }
      }
    });

    test('isWinThrough agrees with isWin for freshly placed slots', () {
      for (final p in kWinPatterns) {
        final last = p.slots.last;
        final before = p.mask & ~(1 << last);
        expect(isWin(before), isFalse);
        expect(isWinThrough(p.mask, last), isTrue, reason: '$p');
      }
    });

    test('empty and single-piece boards are never wins', () {
      expect(isWin(0), isFalse);
      for (var s = 0; s < kSlotCount; s++) {
        expect(isWin(1 << s), isFalse);
      }
    });
  });

  group('bit helpers', () {
    test('size masks partition the board', () {
      expect(kSizeMask[0] | kSizeMask[1] | kSizeMask[2], kFullBoard);
      expect(kSizeMask[0] & kSizeMask[1], 0);
      expect(kSizeMask[1] & kSizeMask[2], 0);
      expect(kSizeMask[0] & kSizeMask[2], 0);
      for (final m in kSizeMask) {
        expect(popcount(m), 9);
      }
    });

    test('cell masks partition the board', () {
      var union = 0;
      for (final m in kCellMask) {
        expect(popcount(m), 3);
        expect(union & m, 0);
        union |= m;
      }
      expect(union, kFullBoard);
    });

    test('slotOf / cellOfSlot / sizeOfSlot round-trip', () {
      for (var c = 0; c < kCellCount; c++) {
        for (var s = 0; s < kSizeCount; s++) {
          final slot = slotOf(c, s);
          expect(cellOfSlot(slot), c);
          expect(sizeOfSlot(slot), s);
        }
      }
    });

    test('trailingZeros is correct for every board bit', () {
      for (var i = 0; i < kSlotCount; i++) {
        expect(trailingZeros(1 << i), i);
        expect(trailingZeros((1 << i) | (0x7FFFFFF & ~((1 << i) - 1) & ~(1 << i))),
            i);
      }
    });

    test('popcount is correct', () {
      expect(popcount(0), 0);
      expect(popcount(kFullBoard), 27);
      expect(popcount(0xB), 3); // 1011
    });

    test('setBits enumerates in ascending order', () {
      expect(setBits(0x25).toList(), [0, 2, 5]); // 100101
      expect(setBits(0).toList(), isEmpty);
    });
  });
}
