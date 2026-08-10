import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shapes_game/app/l10n/app_localizations.dart';
import 'package:shapes_game/core/settings.dart';
import 'package:shapes_game/features/common/game_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A host with the delegates and provider scope the dialogs read from, sized
/// like a small phone so an overflow shows up as a failure rather than an
/// off-screen pixel nobody sees.
late SharedPreferences prefs;

Widget _host(void Function(BuildContext) onReady) => ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        localizationsDelegates: const [
          L10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => onReady(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('game dialogs', () {
    testWidgets('confirm returns true only when confirmed', (tester) async {
      bool? result;
      await tester.pumpWidget(_host((context) async {
        result = await showGameConfirm(
          context,
          title: 'Resign?',
          message: 'Your opponent wins.',
          confirmLabel: 'Resign',
          tone: GameDialogTone.danger,
        );
      }));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Resign?'), findsOneWidget);
      expect(find.text('Your opponent wins.'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse, reason: 'cancel must not read as consent');

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resign'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('dismissing the barrier is a no', (tester) async {
      bool? result;
      await tester.pumpWidget(_host((context) async {
        result = await showGameConfirm(
          context,
          title: 'Quit?',
          confirmLabel: 'Quit',
        );
      }));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // Tap the scrim, well away from the panel.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('prompt returns the trimmed text', (tester) async {
      String? result;
      await tester.pumpWidget(_host((context) async {
        result = await showGamePrompt(
          context,
          title: 'Display name',
          confirmLabel: 'Save',
          initialValue: 'Otter',
        );
      }));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Falcon  ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, 'Falcon');
    });

    testWidgets('prompt cannot be confirmed while empty', (tester) async {
      String? result;
      var returned = false;
      await tester.pumpWidget(_host((context) async {
        result = await showGamePrompt(
          context,
          title: 'Room code',
          confirmLabel: 'Join',
          characterCode: true,
          maxLength: 6,
        );
        returned = true;
      }));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // Starts empty, so the action is inert rather than submitting nothing.
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(returned, isFalse);

      await tester.enterText(find.byType(TextField), 'k7m2q9');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(result, 'K7M2Q9', reason: 'codes are upper-cased as typed');
    });

    testWidgets('action sheet returns the chosen value', (tester) async {
      String? result;
      await tester.pumpWidget(_host((context) async {
        result = await showGameActionSheet<String>(
          context,
          actions: const [
            GameAction(value: 'copy', label: 'Copy', icon: Icons.copy_rounded),
            GameAction(
              value: 'delete',
              label: 'Delete',
              icon: Icons.delete_outline_rounded,
              tone: GameDialogTone.danger,
            ),
          ],
          footnote: 'Edits close after 15 minutes',
        );
      }));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Edits close after 15 minutes'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(result, 'delete');
    });

    testWidgets('survives a large text scale without overflowing',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: L10n.supportedLocales,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 560),
                textScaler: TextScaler.linear(2),
              ),
              child: GameDialogFrame(
                title: 'A title long enough to wrap onto several lines',
                message: 'And a message that also runs on for a good while, '
                    'because accessibility text scales are not optional.',
                icon: Icons.help_outline_rounded,
                actions: [
                  GameDialogActions(
                    confirmLabel: 'Confirm',
                    cancelLabel: 'Cancel',
                    onCancel: () {},
                    onConfirm: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
