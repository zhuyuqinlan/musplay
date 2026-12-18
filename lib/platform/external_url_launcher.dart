import 'dart:io' show Platform, Process, ProcessStartMode;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 打开外部链接（官网注册 / 找回密码 / 其他登录方式）。
abstract interface class ExternalUrlLauncher {
  Future<bool> open(String url);
}

/// 平台实现：Android 使用 Intent，桌面端使用系统默认浏览器。
class PlatformExternalUrlLauncher implements ExternalUrlLauncher {
  const PlatformExternalUrlLauncher();

  static const MethodChannel _channel = MethodChannel(
    'com.zhuyuqinlan.musplay/platform',
  );

  @override
  Future<bool> open(String url) async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final opened = await _channel.invokeMethod<bool>('openExternalUrl', {
          'url': url,
        });
        return opened ?? false;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isWindows) {
        await Process.start('rundll32', [
          'url.dll,FileProtocolHandler',
          url,
        ], mode: ProcessStartMode.detached);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', [url], mode: ProcessStartMode.detached);
        return true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }
}

final externalUrlLauncherProvider = Provider<ExternalUrlLauncher>(
  (ref) => const PlatformExternalUrlLauncher(),
);
