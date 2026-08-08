import 'package:flutter/material.dart';

import 'game_palette.dart';

/// Shared visual language for the casual-game look: gradients, layered
/// shadows and chunky rounded geometry.
///
/// Flat Material defaults read as "utility app". Everything here exists to
/// make surfaces feel like physical, moulded objects — the same thing the
/// board's piece painter does, applied to the rest of the UI.
abstract final class AppDecor {
  static const radiusS = 14.0;
  static const radiusM = 20.0;
  static const radiusL = 28.0;
  static const radiusXL = 36.0;

  /// Background wash behind every screen.
  static LinearGradient background(GamePalette p) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.isDark
            ? [
                Color.lerp(p.background, Colors.white, 0.06)!,
                p.background,
                Color.lerp(p.background, Colors.black, 0.25)!,
              ]
            : [
                Color.lerp(p.background, Colors.white, 0.75)!,
                p.background,
                Color.lerp(p.background, p.boardEdge, 0.55)!,
              ],
        stops: const [0, 0.55, 1],
      );

  /// Raised card / panel gradient.
  static LinearGradient surface(GamePalette p) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(p.boardSurface, Colors.white, p.isDark ? 0.10 : 0.55)!,
          p.boardSurface,
        ],
      );

  /// A saturated button fill built from a single seed colour.
  static LinearGradient button(Color base) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(base, Colors.white, 0.28)!,
          base,
          Color.lerp(base, Colors.black, 0.16)!,
        ],
        stops: const [0, 0.5, 1],
      );

  /// Soft ambient elevation. Two layers: a tight contact shadow and a wide
  /// ambient one — a single blur always looks like a sticker.
  static List<BoxShadow> lift({
    double y = 6,
    double blur = 18,
    Color? tint,
    double opacity = 1,
  }) =>
      [
        BoxShadow(
          color: (tint ?? Colors.black).withValues(alpha: 0.10 * opacity),
          blurRadius: blur,
          offset: Offset(0, y),
        ),
        BoxShadow(
          color: (tint ?? Colors.black).withValues(alpha: 0.06 * opacity),
          blurRadius: blur * 0.35,
          offset: Offset(0, y * 0.35),
        ),
      ];

  /// The chunky bottom edge that makes a button look pressable.
  static BoxShadow bevel(Color base, {double depth = 5}) => BoxShadow(
        color: Color.lerp(base, Colors.black, 0.38)!,
        offset: Offset(0, depth),
      );

  static BoxDecoration card(GamePalette p, {double radius = radiusM}) =>
      BoxDecoration(
        gradient: surface(p),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: p.isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.white.withValues(alpha: 0.9),
          width: 1.5,
        ),
        boxShadow: lift(),
      );

  /// Inset well, for trays and slots.
  static BoxDecoration well(GamePalette p, {double radius = radiusM}) =>
      BoxDecoration(
        color: Color.lerp(p.boardSurface, Colors.black, p.isDark ? 0.18 : 0.05)!,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.boardEdge, width: 1.5),
      );

  static TextStyle title(BuildContext context, {double size = 30}) => TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.8,
        height: 1.05,
        color: Theme.of(context).colorScheme.onSurface,
      );

  static TextStyle label(BuildContext context) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color:
            Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
      );
}
