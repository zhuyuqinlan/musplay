import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/storage/preferences.dart';
import 'features/player/application/player_providers.dart';
import 'features/player/infrastructure/audio_service_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();

  // 桌面端（Linux / Windows）使用 media_kit / libmpv 作为 just_audio 后端；
  // Android 保持 just_audio 原生 ExoPlayer。
  String? engineInitError;
  try {
    JustAudioMediaKit.ensureInitialized(linux: true, windows: true);
  } catch (error) {
    engineInitError = '桌面播放引擎初始化失败，请确认已安装 libmpv（Linux：mpv-libs / libmpv2）。';
    debugPrint('JustAudioMediaKit 初始化失败：$error');
  }

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      if (engineInitError != null)
        engineInitErrorProvider.overrideWithValue(engineInitError),
    ],
  );

  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  } catch (_) {
    // 桌面端或部分环境不支持 audio_session，不影响基本播放
  }

  try {
    final coordinator = container.read(playbackCoordinatorProvider);
    await AudioService.init<MusplayAudioHandler>(
      builder: () => MusplayAudioHandler(coordinator),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.zhuyuqinlan.musplay.playback',
        androidNotificationChannelName: 'Musplay 播放控制',
        androidNotificationChannelDescription: '显示当前播放内容与媒体控制按钮',
        androidStopForegroundOnPause: true,
        fastForwardInterval: Duration(seconds: 15),
        rewindInterval: Duration(seconds: 15),
      ),
    );
  } catch (error) {
    debugPrint('AudioService 初始化失败：$error');
  }

  runApp(
    UncontrolledProviderScope(container: container, child: const MusplayApp()),
  );
}
