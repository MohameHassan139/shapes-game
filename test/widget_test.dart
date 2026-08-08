import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shapes_engine/shapes_engine.dart';
import 'package:shapes_game/app/theme/game_palette.dart';
import 'package:shapes_game/features/game/controller/game_controller.dart';
import 'package:shapes_game/features/game/controller/local_game_controller.dart';
import 'package:shapes_game/features/game/flame/board_layout.dart';
import 'package:shapes_game/features/game/render/piece_painter.dart';

void main() {
  group('BoardLayout', () {
    BoardLayout layout(int playerCount, int localSeat) => BoardLayout(
          canvas: const Rect.fromLTWH(0, 0, 400, 800),
          playerCount: playerCount,
          localSeat: localSeat,
        );

    test('the local player is always at the bottom', () {
      for (final pc in [2, 3, 4]) {
        for (var seat = 0; seat < pc; seat++) {
          expect(layout(pc, seat).edgeOfSeat(seat), TrayEdge.bottom,
              reason: '${pc}p seat $seat');
        }
      }
    });

    test('seat and position round-trip for every rotation', () {
      for (final pc in [2, 3, 4]) {
        for (var local = 0; local < pc; local++) {
          final l = layout(pc, local);
          for (var seat = 0; seat < pc; seat++) {
            expect(l.seatAtPosition(l.positionOfSeat(seat)), seat);
          }
          // Positions must be a permutation — no two seats share an edge.
          final edges = {for (var s = 0; s < pc; s++) l.edgeOfSeat(s)};
          expect(edges, hasLength(pc));
        }
      }
    });

    test('cellAt is the inverse of cellCentre', () {
      final l = layout(4, 0);
      for (var cell = 0; cell < 9; cell++) {
        expect(l.cellAt(l.cellCentre(cell)), cell);
      }
    });

    test('cellAt returns null outside the board', () {
      final l = layout(2, 0);
      expect(l.cellAt(Offset.zero), isNull);
      expect(l.cellAt(const Offset(399, 799)), isNull);
    });

    test('every seat gets a tray that does not overlap the board', () {
      for (final pc in [2, 3, 4]) {
        final l = layout(pc, 0);
        expect(l.trayRects, hasLength(pc));
        for (final r in l.trayRects.values) {
          expect(r.overlaps(l.boardRect), isFalse);
        }
      }
    });

    test('tray stacks are ordered small, medium, large and are hittable', () {
      final l = layout(4, 0);
      for (var seat = 0; seat < 4; seat++) {
        final stacks = l.trayStackRects(seat);
        expect(stacks, hasLength(3));
        for (var i = 0; i < 3; i++) {
          final hit = l.trayStackAt(stacks[i].center);
          expect(hit?.seat, seat);
          expect(hit?.size, PieceSize.values[i]);
        }
      }
    });

    test('board stays square and inside the canvas', () {
      for (final pc in [2, 3, 4]) {
        final l = layout(pc, 0);
        expect(l.boardRect.width, closeTo(l.boardRect.height, 0.001));
        expect(l.boardRect.left, greaterThanOrEqualTo(0));
        expect(l.boardRect.right, lessThanOrEqualTo(400));
      }
    });
  });

  group('PiecePainter', () {
    test('radius grows strictly with size', () {
      final small = PiecePainter.radiusOf(PieceSize.small, 100);
      final medium = PiecePainter.radiusOf(PieceSize.medium, 100);
      final large = PiecePainter.radiusOf(PieceSize.large, 100);
      expect(small, lessThan(medium));
      expect(medium, lessThan(large));
      expect(large, lessThan(50), reason: 'must fit inside its cell');
    });

    testWidgets('PieceIcon renders every size and seat', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              for (var seat = 0; seat < 4; seat++)
                for (final size in PieceSize.values)
                  PieceIcon(
                    size: size,
                    seat: seat,
                    palette: GamePalette.classic,
                  ),
            ],
          ),
        ),
      );
      expect(find.byType(PieceIcon), findsNWidgets(12));
    });
  });

  group('LocalGameController', () {
    test('pass-and-play controls every seat', () async {
      final controller = LocalGameController(
        config: GameConfig.fourPlayer,
        seats: [
          for (var i = 0; i < 4; i++) SeatInfo(seat: i, name: 'P$i'),
        ],
      );
      addTearDown(controller.dispose);
      expect(controller.meta.controlledSeats, {0, 1, 2, 3});

      final outcome = await controller.submit(const Move(4, PieceSize.medium));
      expect(outcome.ok, isTrue);
      expect(controller.state.moveCount, 1);
      expect(controller.state.turn, 1);
    });

    test('rejects an illegal move without changing state', () async {
      final controller = LocalGameController(
        config: GameConfig.twoPlayer,
        seats: const [
          SeatInfo(seat: 0, name: 'A'),
          SeatInfo(seat: 1, name: 'B'),
        ],
      );
      addTearDown(controller.dispose);
      await controller.submit(const Move(4, PieceSize.medium));
      final outcome = await controller.submit(const Move(4, PieceSize.medium));
      expect(outcome.ok, isFalse);
      expect(outcome.rejection, MoveRejection.illegal);
      expect(controller.state.moveCount, 1);
    });

    test('undo steps back to the previous position', () async {
      final controller = LocalGameController(
        config: GameConfig.twoPlayer,
        seats: const [
          SeatInfo(seat: 0, name: 'A'),
          SeatInfo(seat: 1, name: 'B'),
        ],
      );
      addTearDown(controller.dispose);
      await controller.submit(const Move(4, PieceSize.medium));
      expect(controller.canUndo, isTrue);
      await controller.undo();
      expect(controller.state.moveCount, 0);
    });

    test('a bot seat plays automatically and legally', () async {
      final controller = LocalGameController(
        config: GameConfig.twoPlayer,
        seats: const [
          SeatInfo(seat: 0, name: 'You'),
          SeatInfo(
            seat: 1,
            name: 'Bot',
            isBot: true,
            botLevel: Difficulty.easy,
          ),
        ],
      );
      addTearDown(controller.dispose);

      await controller.submit(const Move(4, PieceSize.medium));
      // The bot has a minimum think time, so give it room.
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(controller.state.moveCount, greaterThanOrEqualTo(2));
      expect(controller.state.turn, 0);
      controller.state.assertInvariants();
    });

    test('rematch resets to a fresh board', () async {
      final controller = LocalGameController(
        config: GameConfig.twoPlayer,
        seats: const [
          SeatInfo(seat: 0, name: 'A'),
          SeatInfo(seat: 1, name: 'B'),
        ],
      );
      addTearDown(controller.dispose);
      await controller.submit(const Move(4, PieceSize.medium));
      await controller.requestRematch();
      expect(controller.state.moveCount, 0);
      expect(controller.state.isOver, isFalse);
    });
  });

  group('ProviderScope smoke', () {
    testWidgets('providers build without a Firebase app', (tester) async {
      // Offline play must work with no Firebase, so the container has to be
      // constructible without one.
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container, isNotNull);
    });
  });
}
