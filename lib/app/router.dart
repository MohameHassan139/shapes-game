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
        // Deep link target for invite links: shapesgame.app/j/K7M2Q9
        GoRoute(
          path: '${Routes.join}/:code',
          redirect: (_, state) =>
              '${Routes.room}/${state.pathParameters['code']}',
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
