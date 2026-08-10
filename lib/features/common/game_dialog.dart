import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/theme/app_decor.dart';
import '../../core/settings.dart';
import 'juicy_button.dart';

/// The app's dialogs.
///
/// Material's `AlertDialog` is a flat sheet with two text links, which reads as
/// a system prompt interrupting the game rather than a part of it. These use
/// the same moulded surfaces, bevelled buttons and layered shadows as the
/// board, so a question feels like it comes from the game.
///
/// Everything routes through [showGameDialog] so the scrim, the entry
/// animation and the reduce-motion setting are decided once.

/// Colour roles for a dialog's icon badge and primary action.
enum GameDialogTone { neutral, primary, danger, success }

extension on GameDialogTone {
  Color colour(BuildContext context) => switch (this) {
        GameDialogTone.neutral =>
          Theme.of(context).colorScheme.surfaceContainerHighest,
        GameDialogTone.primary => Theme.of(context).colorScheme.primary,
        GameDialogTone.danger => const Color(0xFFE8384F),
        GameDialogTone.success => const Color(0xFF3ECF6B),
      };
}

/// Shows [builder] as a game dialog and returns its result.
///
/// Uses `showGeneralDialog` rather than `showDialog` for control over the
/// transition: a dialog that scales in from slightly small reads as an object
/// arriving, where a straight fade reads as a page load.
Future<T?> showGameDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final reduceMotion =
      ProviderScope.containerOf(context).read(settingsProvider).reduceMotion;
  final t = L10n.of(context);

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: t.close,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (context, _, __) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.88, end: 1).animate(curved),
          // The blur is tied to the animation so the board softens as the
          // dialog arrives instead of snapping out of focus.
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: 3 * animation.value,
              sigmaY: 3 * animation.value,
            ),
            child: child,
          ),
        ),
      );
    },
  );
}

/// The moulded panel every dialog sits in.
class GameDialogFrame extends ConsumerWidget {
  const GameDialogFrame({
    super.key,
    required this.title,
    required this.actions,
    this.message,
    this.icon,
    this.tone = GameDialogTone.primary,
    this.content,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final GameDialogTone tone;

  /// Anything between the message and the buttons — a text field, a list.
  final Widget? content;

  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(paletteProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = tone.colour(context);

    // The prompt variants open a keyboard, which on a short screen would sit
    // over a strictly-centred dialog. Insetting by the viewInsets lifts it
    // clear, and the scroll view keeps a tall dialog (or a large text scale)
    // reachable instead of overflowing.
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Material(
            type: MaterialType.transparency,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
              decoration: AppDecor.card(palette, radius: AppDecor.radiusL)
                  .copyWith(boxShadow: AppDecor.lift(y: 14, blur: 40)),
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        gradient: AppDecor.button(accent),
                        shape: BoxShape.circle,
                        boxShadow: AppDecor.lift(y: 4, blur: 14, tint: accent),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      child: Icon(icon, color: Colors.white, size: 30),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppDecor.title(context, size: 21),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: onSurface.withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                  if (content != null) ...[
                    const SizedBox(height: 18),
                    content!,
                  ],
                    const SizedBox(height: 22),
                    ...actions,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cancel on the left, the real action on the right and obviously pressable.
class GameDialogActions extends StatelessWidget {
  const GameDialogActions({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
    this.cancelLabel,
    this.onCancel,
    this.tone = GameDialogTone.primary,
    this.confirmIcon,
    this.confirmEnabled = true,
  });

  final String confirmLabel;
  final VoidCallback? onConfirm;
  final String? cancelLabel;
  final VoidCallback? onCancel;
  final GameDialogTone tone;
  final IconData? confirmIcon;
  final bool confirmEnabled;

  @override
  Widget build(BuildContext context) {
    final t = L10n.of(context);
    final confirm = JuicyButton(
      label: confirmLabel,
      icon: confirmIcon,
      color: tone.colour(context),
      height: 54,
      fontSize: 16,
      enabled: confirmEnabled,
      onPressed: confirmEnabled ? onConfirm : null,
    );

    if (onCancel == null) return confirm;

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 54,
            child: TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppDecor.radiusM),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(cancelLabel ?? t.cancel),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(flex: 3, child: confirm),
      ],
    );
  }
}

/// A yes/no question. Returns true only when the player confirms.
Future<bool> showGameConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String? cancelLabel,
  IconData icon = Icons.help_outline_rounded,
  GameDialogTone tone = GameDialogTone.primary,
  IconData? confirmIcon,
}) async {
  final result = await showGameDialog<bool>(
    context,
    builder: (ctx) => GameDialogFrame(
      title: title,
      message: message,
      icon: icon,
      tone: tone,
      actions: [
        GameDialogActions(
          tone: tone,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          confirmIcon: confirmIcon,
          onCancel: () => Navigator.of(ctx).pop(false),
          onConfirm: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Asks for a line of text. Returns null when cancelled.
Future<String?> showGamePrompt(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String initialValue = '',
  String? hintText,
  IconData icon = Icons.edit_rounded,
  int maxLength = 100,
  int maxLines = 1,
  bool autoCapitalise = false,
  bool characterCode = false,
  GameDialogTone tone = GameDialogTone.primary,
}) {
  return showGameDialog<String>(
    context,
    builder: (ctx) => _PromptDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      initialValue: initialValue,
      hintText: hintText,
      icon: icon,
      maxLength: maxLength,
      maxLines: maxLines,
      autoCapitalise: autoCapitalise,
      characterCode: characterCode,
      tone: tone,
    ),
  );
}

class _PromptDialog extends ConsumerStatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.initialValue,
    required this.hintText,
    required this.icon,
    required this.maxLength,
    required this.maxLines,
    required this.autoCapitalise,
    required this.characterCode,
    required this.tone,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String initialValue;
  final String? hintText;
  final IconData icon;
  final int maxLength;
  final int maxLines;
  final bool autoCapitalise;

  /// Renders as widely-spaced capitals, for room codes.
  final bool characterCode;

  final GameDialogTone tone;

  @override
  ConsumerState<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends ConsumerState<_PromptDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);
  late bool _valid = widget.initialValue.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final valid = _controller.text.trim().isNotEmpty;
      if (valid != _valid) setState(() => _valid = valid);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_valid) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(paletteProvider);

    return GameDialogFrame(
      title: widget.title,
      message: widget.message,
      icon: widget.icon,
      tone: widget.tone,
      content: Container(
        decoration: AppDecor.well(palette, radius: AppDecor.radiusM),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: widget.maxLength,
          maxLines: widget.maxLines,
          textAlign: widget.characterCode ? TextAlign.center : TextAlign.start,
          textCapitalization: widget.autoCapitalise
              ? TextCapitalization.characters
              : TextCapitalization.sentences,
          inputFormatters: widget.characterCode
              ? [UpperCaseFormatter()]
              : const <TextInputFormatter>[],
          textInputAction: widget.maxLines == 1
              ? TextInputAction.done
              : TextInputAction.newline,
          onSubmitted: (_) => _submit(),
          style: widget.characterCode
              ? const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 8,
                )
              : const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: widget.hintText,
            counterText: '',
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
      actions: [
        GameDialogActions(
          tone: widget.tone,
          confirmLabel: widget.confirmLabel,
          confirmEnabled: _valid,
          onCancel: () => Navigator.of(context).pop(),
          onConfirm: _submit,
        ),
      ],
    );
  }
}

/// Uppercases as you type, so a room code looks like a room code.
class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// One choice in a [showGameActionSheet].
class GameAction<T> {
  const GameAction({
    required this.value,
    required this.label,
    required this.icon,
    this.tone = GameDialogTone.neutral,
  });

  final T value;
  final String label;
  final IconData icon;
  final GameDialogTone tone;
}

/// A bottom sheet of actions, styled to match the dialogs.
Future<T?> showGameActionSheet<T>(
  BuildContext context, {
  required List<GameAction<T>> actions,
  String? footnote,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final palette = ref.watch(paletteProvider);
        final onSurface = Theme.of(ctx).colorScheme.onSurface;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              decoration: AppDecor.card(palette, radius: AppDecor.radiusL),
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: onSurface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  for (final action in actions)
                    _ActionRow(
                      action: action,
                      onTap: () => Navigator.of(ctx).pop(action.value),
                    ),
                  if (footnote != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                      child: Text(
                        footnote,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ActionRow<T> extends StatelessWidget {
  const _ActionRow({required this.action, required this.onTap});

  final GameAction<T> action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final danger = action.tone == GameDialogTone.danger;
    final colour = danger
        ? const Color(0xFFE8384F)
        : Theme.of(context).colorScheme.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppDecor.radiusM),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Icon(action.icon, size: 22, color: colour),
            const SizedBox(width: 14),
            Text(
              action.label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colour,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
