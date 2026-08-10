import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/settings.dart';
import '../data/presence_repository.dart';
import '../services/audio_service.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';
import 'theme/app_theme.dart';

final routerProvider = Provider<GoRouter>((ref) => buildRouter());

class ShapesApp extends ConsumerWidget {
  const ShapesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch audioServiceProvider to keep AudioService active throughout app lifecycle
    ref.watch(audioServiceProvider);
    // Publishes online/away/in-game for the friends list. No-op when offline.
    ref.watch(presenceBootstrapProvider);

    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Shapes Game',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(settings.palette),
      routerConfig: router,
      locale: settings.locale,
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        // Cap text scaling so the board and HUD never clip, while still
        // honouring large-text accessibility settings.
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 2.0),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
