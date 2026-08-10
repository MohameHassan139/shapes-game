import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/chat/chat_list_screen.dart';
import '../features/chat/chat_thread_screen.dart';
import '../features/friends/friends_screen.dart';
import '../features/game/game_screen.dart';
import '../features/home/home_screen.dart';
import '../features/online/online_hub_screen.dart';
import '../features/online/room_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/setup/game_launch.dart';
import '../features/setup/setup_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/tutorial/tutorial_screen.dart';

/// Invite links, in one place so sharing and parsing cannot drift.
///
/// Two forms have to work:
///  * `shapesgame://j/K7M2Q9` — opens the app with nothing deployed anywhere,
///    which is why shared invites lead with it.
///  * `https://shapesgame.app/j/K7M2Q9` — pretty and tappable in any chat app,
///    but it only opens the app directly once the domain serves
///    `assetlinks.json` / `apple-app-site-association`.
abstract final class InviteLink {
  static const scheme = 'shapesgame';
  static const host = 'shapesgame.app';

  static String app(String code) => '$scheme://j/$code';
  static String web(String code) => 'https://$host/j/$code';

  /// The room code in [uri], or null if it is not an invite.
  ///
  /// The two forms parse differently and that is the whole trap: a custom
  /// scheme puts `j` in the *host* and the code in the path, while the https
  /// form puts both in the path. Matching on path alone silently drops every
  /// `shapesgame://` link.
  static String? codeOf(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.host == 'j' && segments.isNotEmpty) return _clean(segments.first);
    if (segments.length >= 2 && segments.first == 'j') {
      return _clean(segments[1]);
    }
    return null;
  }

  static String? _clean(String raw) {
    final code = raw.trim().toUpperCase();
    return code.isEmpty ? null : code;
  }
}

abstract final class Routes {
  static const home = '/';
  static const setup = '/setup';
  static const game = '/game';
  static const online = '/online';
  static const room = '/room';
  static const join = '/j';
  static const friends = '/friends';
  static const chats = '/chats';
  static const chat = '/chat';
  static const profile = '/profile';
  static const settings = '/settings';
  static const tutorial = '/tutorial';
}

GoRouter buildRouter() => GoRouter(
      initialLocation: Routes.home,
      // Deep links arrive here before route matching, which is the only place
      // that can see the URI's host. go_router matches on path alone, so
      // `shapesgame://j/CODE` would otherwise look like a request for `/CODE`.
      redirect: (_, state) {
        final code = InviteLink.codeOf(state.uri);
        return code == null ? null : '${Routes.room}/$code';
      },
      routes: [
        GoRoute(
          path: Routes.home,
          builder: (_, __) => const HomeScreen(),
        ),
        GoRoute(
          path: Routes.setup,
          builder: (_, state) => SetupScreen(
            mode: state.extra as LaunchMode? ?? LaunchMode.vsComputer,
          ),
        ),
        GoRoute(
          path: Routes.game,
          builder: (_, state) => GameScreen(launch: state.extra! as GameLaunch),
        ),
        GoRoute(
          path: Routes.online,
          builder: (_, __) => const OnlineHubScreen(),
        ),
        GoRoute(
          path: '${Routes.room}/:code',
          builder: (_, state) =>
              RoomScreen(code: state.pathParameters['code']!),
        ),
        // Kept so an in-app `context.go('/j/CODE')` still resolves; external
        // links are handled by the top-level redirect above.
        GoRoute(
          path: '${Routes.join}/:code',
          redirect: (_, state) =>
              '${Routes.room}/${state.pathParameters['code']!.toUpperCase()}',
        ),
        GoRoute(
          path: Routes.friends,
          builder: (_, __) => const FriendsScreen(),
        ),
        GoRoute(
          path: Routes.chats,
          builder: (_, __) => const ChatListScreen(),
        ),
        GoRoute(
          path: '${Routes.chat}/:uid',
          builder: (_, state) => ChatThreadScreen(
            otherUid: state.pathParameters['uid']!,
            otherName: state.uri.queryParameters['name'] ?? '',
          ),
        ),
        GoRoute(
          path: Routes.profile,
          builder: (_, __) => const ProfileScreen(),
        ),
        GoRoute(
          path: Routes.settings,
          builder: (_, __) => const SettingsScreen(),
        ),
        GoRoute(
          path: Routes.tutorial,
          builder: (_, __) => const TutorialScreen(),
        ),
      ],
      errorBuilder: (_, state) => Scaffold(
        body: Center(child: Text('Route not found: ${state.uri}')),
      ),
    );
