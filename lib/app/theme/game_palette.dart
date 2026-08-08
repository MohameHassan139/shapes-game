import 'package:flutter/material.dart';

/// The four seat colours, taken from the physical product.
///
/// Seat index -> colour is fixed and must never depend on display order, or
/// replays and server validation would disagree with the client.
enum SeatColour {
  red(0xFFE8384F, 0xFFB81F35),
  blue(0xFF3FA9E0, 0xFF1C7CAE),
  green(0xFF4FBE2E, 0xFF2E8C15),
  yellow(0xFFF5B301, 0xFFC08A00);

  const SeatColour(this._base, this._dark);
  final int _base;
  final int _dark;

  Color get color => Color(_base);
  Color get shade => Color(_dark);

  static SeatColour of(int seat) => SeatColour.values[seat % 4];
}

/// Everything the board painter needs, so themes are a data swap rather than
/// a code branch.
@immutable
class GamePalette {
  const GamePalette({
    required this.id,
    required this.boardSurface,
    required this.boardEdge,
    required this.engrave,
    required this.engraveDeep,
    required this.background,
    required this.seatColors,
    required this.seatShades,
    this.pieceHighlight = const Color(0x66FFFFFF),
  });

  final String id;
  final Color boardSurface;
  final Color boardEdge;

  /// Empty slot outlines — the moulded look of the real board.
  final Color engrave;
  final Color engraveDeep;
  final Color background;
  final List<Color> seatColors;
  final List<Color> seatShades;
  final Color pieceHighlight;

  Color seat(int i) => seatColors[i % 4];
  Color seatShade(int i) => seatShades[i % 4];

  static const classic = GamePalette(
    id: 'classic',
    boardSurface: Color(0xFFF4F6F8),
    boardEdge: Color(0xFFE1E7EC),
    engrave: Color(0xFFDCE3E8),
    engraveDeep: Color(0xFFC6D0D8),
    background: Color(0xFFEFF3F6),
    seatColors: [
      Color(0xFFE8384F),
      Color(0xFF3FA9E0),
      Color(0xFF4FBE2E),
      Color(0xFFF5B301),
    ],
    seatShades: [
      Color(0xFFB81F35),
      Color(0xFF1C7CAE),
      Color(0xFF2E8C15),
      Color(0xFFC08A00),
    ],
  );

  static const dark = GamePalette(
    id: 'dark',
    boardSurface: Color(0xFF232B33),
    boardEdge: Color(0xFF161C22),
    engrave: Color(0xFF313B45),
    engraveDeep: Color(0xFF3D4854),
    background: Color(0xFF141A1F),
    seatColors: [
      Color(0xFFFF5C70),
      Color(0xFF56BEF0),
      Color(0xFF6BD84A),
      Color(0xFFFFC831),
    ],
    seatShades: [
      Color(0xFFC53049),
      Color(0xFF2A87BC),
      Color(0xFF3F9E27),
      Color(0xFFCB9400),
    ],
  );

  static const neon = GamePalette(
    id: 'neon',
    boardSurface: Color(0xFF1B1233),
    boardEdge: Color(0xFF120C24),
    engrave: Color(0xFF2E2154),
    engraveDeep: Color(0xFF3D2C6E),
    background: Color(0xFF0E0920),
    seatColors: [
      Color(0xFFFF3D77),
      Color(0xFF29E7FF),
      Color(0xFF5CFF9D),
      Color(0xFFFFE55C),
    ],
    seatShades: [
      Color(0xFFC01E54),
      Color(0xFF00A9C4),
      Color(0xFF1FC46A),
      Color(0xFFC9AE23),
    ],
  );

  static const wood = GamePalette(
    id: 'wood',
    boardSurface: Color(0xFFE8D5B7),
    boardEdge: Color(0xFFC9AE86),
    engrave: Color(0xFFD3BC98),
    engraveDeep: Color(0xFFB89A70),
    background: Color(0xFFDCC5A2),
    seatColors: [
      Color(0xFFC0392B),
      Color(0xFF2E6F95),
      Color(0xFF4A7C2F),
      Color(0xFFD4930A),
    ],
    seatShades: [
      Color(0xFF8E2A20),
      Color(0xFF1F4F6B),
      Color(0xFF345920),
      Color(0xFF9E6D07),
    ],
  );

  static const candy = GamePalette(
    id: 'candy',
    boardSurface: Color(0xFFFFF3F8),
    boardEdge: Color(0xFFFFD9E8),
    engrave: Color(0xFFFFE0EC),
    engraveDeep: Color(0xFFFFC2DA),
    background: Color(0xFFFFEBF3),
    seatColors: [
      Color(0xFFFF6B9D),
      Color(0xFF6BC5FF),
      Color(0xFF7BE39A),
      Color(0xFFFFD166),
    ],
    seatShades: [
      Color(0xFFD44878),
      Color(0xFF3F97D0),
      Color(0xFF4CB973),
      Color(0xFFD1A430),
    ],
  );

  static const all = [classic, dark, neon, wood, candy];

  static GamePalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => classic);

  bool get isDark =>
      ThemeData.estimateBrightnessForColor(background) == Brightness.dark;
}
