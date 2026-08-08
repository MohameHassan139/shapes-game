/// The three concentric piece sizes.
///
/// Ordinal order is load-bearing: it defines "ascending" for win condition 2.
enum PieceSize {
  small,
  medium,
  large;

  static const values3 = [PieceSize.small, PieceSize.medium, PieceSize.large];

  static PieceSize fromIndex(int i) => PieceSize.values[i];

  /// Physical silhouette, mirroring the real toy. Size and shape encode the
  /// same information so the board stays readable without color or fine size
  /// discrimination.
  PieceShape get shape => switch (this) {
        PieceSize.small => PieceShape.triangle,
        PieceSize.medium => PieceShape.ring,
        PieceSize.large => PieceShape.square,
      };
}

enum PieceShape { triangle, ring, square }
