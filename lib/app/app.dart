import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../features/player/application/player_providers.dart';
import '../features/settings/application/theme_mode_controller.dart';
import 'layout/mini_player_controller.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Musplay 应用根组件。
class MusplayApp extends ConsumerWidget {
  const MusplayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space, control: true): () =>
            ref.read(playbackCoordinatorProvider).togglePlayPause(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true):
            () => ref.read(playbackCoordinatorProvider).previous(),
        const SingleActivator(LogicalKeyboardKey.arrowRight, control: true):
            () => ref.read(playbackCoordinatorProvider).next(),
        const SingleActivator(
          LogicalKeyboardKey.keyM,
          control: true,
          shift: true,
        ): () => ref.read(miniPlayerEnabledProvider.notifier).toggle(),
      },
      child: Focus(
        autofocus: true,
        child: MaterialApp.router(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeMode,
          routerConfig: router,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
        ),
      ),
    );
  }
}
