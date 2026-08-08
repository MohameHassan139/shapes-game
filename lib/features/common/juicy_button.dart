import 'package:flutter/material.dart';

import '../../app/theme/app_decor.dart';

/// A chunky, pressable button with a bevelled bottom edge.
///
/// The bevel is what sells it: on press the button travels down by exactly the
/// bevel depth and the bevel collapses, so the surface reads as a physical key
/// being depressed rather than a rectangle changing colour.
class JuicyButton extends StatefulWidget {
  const JuicyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.foreground = Colors.white,
    this.height = 60,
    this.fontSize = 18,
    this.expand = true,
    this.enabled = true,
    this.badge,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final Color foreground;
  final double height;
  final double fontSize;
  final bool expand;
  final bool enabled;

  /// Small trailing chip, e.g. "NEW" or a level number.
  final Widget? badge;

  @override
  State<JuicyButton> createState() => _JuicyButtonState();
}

class _JuicyButtonState extends State<JuicyButton> {
  bool _down = false;

  static const _bevel = 5.0;

  bool get _active => widget.enabled && widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final base = widget.color ?? Theme.of(context).colorScheme.primary;
    final colour = _active ? base : Color.lerp(base, Colors.grey, 0.6)!;
    final travel = _down ? _bevel : 0.0;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 70),
      curve: Curves.easeOut,
      height: widget.height,
      margin: EdgeInsets.only(top: travel, bottom: _bevel - travel),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        gradient: AppDecor.button(colour),
        borderRadius: BorderRadius.circular(AppDecor.radiusM),
        boxShadow: [
          if (!_down) AppDecor.bevel(colour),
          if (_active && !_down)
            BoxShadow(
              color: colour.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
        ],
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, color: widget.foreground, size: widget.fontSize + 4),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.3,
                color: widget.foreground,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    offset: const Offset(0, 1),
                    blurRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          if (widget.badge != null) ...[
            const SizedBox(width: 10),
            widget.badge!,
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: _active,
      label: widget.label,
      child: GestureDetector(
        onTapDown: _active ? (_) => setState(() => _down = true) : null,
        onTapUp: _active ? (_) => setState(() => _down = false) : null,
        onTapCancel: _active ? () => setState(() => _down = false) : null,
        onTap: _active ? widget.onPressed : null,
        child: content,
      ),
    );
  }
}

/// Small circular icon button with the same tactile treatment.
class JuicyIconButton extends StatefulWidget {
  const JuicyIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.color,
    this.size = 46,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final String? tooltip;

  @override
  State<JuicyIconButton> createState() => _JuicyIconButtonState();
}

class _JuicyIconButtonState extends State<JuicyIconButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = widget.color ?? scheme.surfaceContainerHighest;
    final onBase = ThemeData.estimateBrightnessForColor(base) == Brightness.dark
        ? Colors.white
        : scheme.onSurface;

    return Tooltip(
      message: widget.tooltip ?? '',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          width: widget.size,
          height: widget.size,
          margin: EdgeInsets.only(top: _down ? 3 : 0, bottom: _down ? 0 : 3),
          decoration: BoxDecoration(
            gradient: AppDecor.button(base),
            shape: BoxShape.circle,
            boxShadow: [if (!_down) AppDecor.bevel(base, depth: 3)],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 1.2,
            ),
          ),
          child: Icon(widget.icon, color: onBase, size: widget.size * 0.46),
        ),
      ),
    );
  }
}
