import 'package:shapes_engine/shapes_engine.dart';

import '../game/controller/game_controller.dart';

enum LaunchMode { passAndPlay, vsComputer, online, tutorial }

/// Everything needed to open the game screen. Passed as the router `extra`.
class GameLaunch {
  const GameLaunch({
    required this.mode,
    required this.config,
    required this.seats,
    this.onlineGameId,
    this.localSeat = 0,
    this.turnSeconds,
    this.startingSeat = 0,
  });

  final LaunchMode mode;
  final GameConfig config;
  final List<SeatInfo> seats;
  final String? onlineGameId;
  final int localSeat;
  final int? turnSeconds;

  /// Which seat opens. Rotated between games — see
  /// `SettingsNotifier.nextStartingSeat`.
  final int startingSeat;

  /// Builds the seat list for an offline game: seat 0 is the human, the rest
  /// are bots of the chosen difficulty (or all humans for pass-and-play).
  static List<SeatInfo> offlineSeats({
    required LaunchMode mode,
    required int playerCount,
    required Difficulty difficulty,
    required String humanName,
    List<String>? passAndPlayNames,
  }) =>
      List.generate(playerCount, (seat) {
        if (mode == LaunchMode.passAndPlay) {
          return SeatInfo(
            seat: seat,
            name: passAndPlayNames != null && seat < passAndPlayNames.length
                ? passAndPlayNames[seat]
                : 'Player ${seat + 1}',
          );
        }
        if (seat == 0) return SeatInfo(seat: 0, name: humanName);
        final personality = BotPersonality.forDifficulty(difficulty);
        return SeatInfo(
          seat: seat,
          name: playerCount > 2
              ? '${personality.displayName} $seat'
              : personality.displayName,
          isBot: true,
          botLevel: difficulty,
          avatarId: 'bot_${difficulty.index}',
        );
      });
}
