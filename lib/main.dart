import 'dart:async';
import 'dart:io' show Platform;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/network/network_providers.dart';
import 'core/network/provider_retry.dart';
import 'core/storage/app_paths.dart';
import 'core/storage/preferences.dart';
import 'core/utils/bundled_libmpv.dart';
import 'features/player/application/playback_heartbeat.dart';
import 'features/player/application/player_providers.dart';
import 'features/player/infrastructure/audio_service_handler.dart';
import 'features/settings/application/global_hotkeys_controller.dart';
import 'platform/desktop/desktop_integration.dart';
import 'platform/desktop/global_hotkey_registrar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  final storagePaths = AppStoragePaths(await getApplicationSupportDirectory());
  storagePaths.ensureDirectories();

  // 随应用分发 LGPL libmpv 的许可证与源码信息（Linux bundle 内置 libmpv.so.2）。
  LicenseRegistry.addLicense(() async* {
    final notice = await rootBundle.loadString('third_party/libmpv/README.txt');
    final licenses = await rootBundle.loadString(
      'third_party/libmpv/THIRD_PARTY_LICENSES.txt',
    );
    yield LicenseEntryWithLineBreaks([
      'libmpv (LGPL-3.0-or-later)',
    ], '$notice\n\n$licenses');
  });

  // 桌面端（Linux / Windows）使用 media_kit / libmpv 作为 just_audio 后端；
  // Android 保持 just_audio 原生 ExoPlayer。Linux 优先使用随应用分发的
  // libmpv，不依赖系统安装的 mpv / libmpv。
  String? engineInitError;
  try {
    final libmpvPath = findBundledLibmpv();
    JustAudioMediaKit.ensureInitialized(
      linux: true,
      windows: true,
      libmpv: libmpvPath,
    );
  } catch (error) {
    engineInitError = '桌面播放引擎初始化失败，请确认应用包完整（缺少 libmpv 动态库）。';
    debugPrint('JustAudioMediaKit 初始化失败：$error');
  }

  final container = ProviderContainer(
    retry: appProviderRetry,
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      appStoragePathsProvider.overrideWithValue(storagePaths),
      if (engineInitError != null)
        engineInitErrorProvider.overrideWithValue(engineInitError),
    ],
  );

  // 防风控基础：补齐 buvid3/4、b_nut 与 bili_ticket 设备 Cookie（后台执行，
  // 失败不阻塞启动）。
  unawaited(container.read(biliTicketServiceProvider).ensureDeviceIdentity());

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
        androidNotificationIcon: 'drawable/ic_stat_music',
        notificationColor: Color(0xFF6E56CF),
        // 暂停时保持前台服务与媒体通知，确保下拉媒体卡片和系统灵动胶囊
        // 持续存在，并避免后台恢复播放时触发前台服务启动限制。
        androidStopForegroundOnPause: false,
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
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

  if (Platform.isLinux || Platform.isWindows) {
    unawaited(() async {
      await container
          .read(globalHotkeysControllerProvider.notifier)
          .initialize();
      if (Platform.isLinux) {
        await cleanUpStaleKdeGlobalShortcuts();
      }
    }());
    unawaited(
      DesktopIntegration.instance.initialize(
        preferences: preferences,
        coordinator: container.read(playbackCoordinatorProvider),
      ),
    );
  }

  // 播放心跳上报：模拟网页端播放行为信号，降低移动端播放风控概率。
  container.read(playbackHeartbeatProvider);
}
