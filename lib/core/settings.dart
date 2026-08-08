import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shapes_engine/shapes_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme/game_palette.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.sound = true,
    this.music = false,
    this.haptics = true,
    this.themeId = 'classic',
    this.colourblindMarks = false,
    this.reduceMotion = false,
    this.localeCode,
    this.allowStrangerChat = false,
    this.allowSpectators = true,
    this.presenceVisible = true,
    this.lastPlayerCount = 2,
    this.lastDifficulty = Difficulty.medium,
    this.tutorialDone = false,
    this.unlockedDifficulty = Difficulty.medium,
    this.gameCounter = 0,
  });

  final bool sound;
  final bool music;
  final bool haptics;
  final String themeId;
  final bool colourblindMarks;
  final bool reduceMotion;

  /// null follows the system locale.
  final String? localeCode;

  /// Off by default. Free text is unlocked between accepted friends; everyone
  /// else gets emotes. See docs/07 §4.2.
  final bool allowStrangerChat;
  final bool allowSpectators;
  final bool presenceVisible;

  final int lastPlayerCount;
  final Difficulty lastDifficulty;
  final bool tutorialDone;

  /// Tiers above this are locked until the one below is beaten.
  final Difficulty unlockedDifficulty;

  /// Offline games started. Drives the alternating opening seat.
  final int gameCounter;

  GamePalette get palette => GamePalette.byId(themeId);

  Locale? get locale => localeCode == null ? null : Locale(localeCode!);

  bool isUnlocked(Difficulty d) => d.index <= unlockedDifficulty.index;

  AppSettings copyWith({
    bool? sound,
    bool? music,
    bool? haptics,
    String? themeId,
    bool? colourblindMarks,
    bool? reduceMotion,
    String? localeCode,
    bool clearLocale = false,
    bool? allowStrangerChat,
    bool? allowSpectators,
    bool? presenceVisible,
    int? lastPlayerCount,
    Difficulty? lastDifficulty,
    bool? tutorialDone,
    Difficulty? unlockedDifficulty,
    int? gameCounter,
  }) =>
      AppSettings(
        sound: sound ?? this.sound,
        music: music ?? this.music,
        haptics: haptics ?? this.haptics,
        themeId: themeId ?? this.themeId,
        colourblindMarks: colourblindMarks ?? this.colourblindMarks,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        localeCode: clearLocale ? null : (localeCode ?? this.localeCode),
        allowStrangerChat: allowStrangerChat ?? this.allowStrangerChat,
        allowSpectators: allowSpectators ?? this.allowSpectators,
        presenceVisible: presenceVisible ?? this.presenceVisible,
        lastPlayerCount: lastPlayerCount ?? this.lastPlayerCount,
        lastDifficulty: lastDifficulty ?? this.lastDifficulty,
        tutorialDone: tutorialDone ?? this.tutorialDone,
        unlockedDifficulty: unlockedDifficulty ?? this.unlockedDifficulty,
        gameCounter: gameCounter ?? this.gameCounter,
      );
}

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._prefs) : super(_read(_prefs));

  final SharedPreferences _prefs;

  static AppSettings _read(SharedPreferences p) => AppSettings(
        sound: p.getBool('sound') ?? true,
        music: p.getBool('music') ?? false,
        haptics: p.getBool('haptics') ?? true,
        themeId: p.getString('themeId') ?? 'classic',
        colourblindMarks: p.getBool('colourblind') ?? false,
        reduceMotion: p.getBool('reduceMotion') ?? false,
        localeCode: p.getString('locale'),
        allowStrangerChat: p.getBool('strangerChat') ?? false,
        allowSpectators: p.getBool('spectators') ?? true,
        presenceVisible: p.getBool('presenceVisible') ?? true,
        lastPlayerCount: p.getInt('lastPlayerCount') ?? 2,
        lastDifficulty:
            Difficulty.fromName(p.getString('lastDifficulty') ?? 'medium'),
        tutorialDone: p.getBool('tutorialDone') ?? false,
        unlockedDifficulty:
            Difficulty.fromName(p.getString('unlocked') ?? 'medium'),
        gameCounter: p.getInt('gameCounter') ?? 0,
      );

  Future<void> _persist(AppSettings s) async {
    state = s;
    await Future.wait([
      _prefs.setBool('sound', s.sound),
      _prefs.setBool('music', s.music),
      _prefs.setBool('haptics', s.haptics),
      _prefs.setString('themeId', s.themeId),
      _prefs.setBool('colourblind', s.colourblindMarks),
      _prefs.setBool('reduceMotion', s.reduceMotion),
      _prefs.setBool('strangerChat', s.allowStrangerChat),
      _prefs.setBool('spectators', s.allowSpectators),
      _prefs.setBool('presenceVisible', s.presenceVisible),
      _prefs.setInt('lastPlayerCount', s.lastPlayerCount),
      _prefs.setString('lastDifficulty', s.lastDifficulty.name),
      _prefs.setBool('tutorialDone', s.tutorialDone),
      _prefs.setString('unlocked', s.unlockedDifficulty.name),
      _prefs.setInt('gameCounter', s.gameCounter),
      if (s.localeCode != null)
        _prefs.setString('locale', s.localeCode!)
      else
        _prefs.remove('locale'),
    ]);
  }

  void setSound(bool v) => _persist(state.copyWith(sound: v));
  void setMusic(bool v) => _persist(state.copyWith(music: v));
  void setHaptics(bool v) => _persist(state.copyWith(haptics: v));
  void setTheme(String id) => _persist(state.copyWith(themeId: id));
  void setColourblind(bool v) => _persist(state.copyWith(colourblindMarks: v));
  void setReduceMotion(bool v) => _persist(state.copyWith(reduceMotion: v));
  void setAllowStrangerChat(bool v) =>
      _persist(state.copyWith(allowStrangerChat: v));
  void setAllowSpectators(bool v) => _persist(state.copyWith(allowSpectators: v));
  void setPresenceVisible(bool v) => _persist(state.copyWith(presenceVisible: v));
  void setTutorialDone(bool v) => _persist(state.copyWith(tutorialDone: v));

  void setLocale(String? code) => _persist(
        code == null
            ? state.copyWith(clearLocale: true)
            : state.copyWith(localeCode: code),
      );

  void rememberSetup(int playerCount, Difficulty difficulty) => _persist(
        state.copyWith(
          lastPlayerCount: playerCount,
          lastDifficulty: difficulty,
        ),
      );

  /// Which seat opens the next offline game, rotating every time.
  ///
  /// Moving first is a large advantage here — at 2 players it is a *proven*
  /// forced win — so a player who always opens beats every difficulty, and one
  /// who never opens loses to all of them. Alternating is the only fair
  /// arrangement, and it is deterministic so it feels fair rather than lucky.
  int nextStartingSeat(int playerCount) {
    final seat = state.gameCounter % playerCount;
    _persist(state.copyWith(gameCounter: state.gameCounter + 1));
    return seat;
  }

  /// Beating a tier unlocks the next one up.
  void recordAiWin(Difficulty beaten) {
    final next = beaten.index + 1;
    if (next < Difficulty.values.length &&
        Difficulty.values[next].index > state.unlockedDifficulty.index) {
      _persist(state.copyWith(unlockedDifficulty: Difficulty.values[next]));
    }
  }
}

/// Overridden in main() once SharedPreferences has loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  return SettingsNotifier(ref.watch(sharedPreferencesProvider));
});

final paletteProvider = Provider<GamePalette>(
  (ref) => ref.watch(settingsProvider).palette,
);
