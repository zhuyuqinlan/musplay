import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../network/bilibili_exception.dart';

/// 可注入的断网 / 超时提示服务（测试时可覆盖 [networkFailureNotifierProvider]）。
final networkFailureNotifierProvider = Provider<NetworkFailureNotifier>(
  (ref) => networkFailureNotifier,
);

/// 全局根 `ScaffoldMessenger` 的 key，由 `MaterialApp.router` 挂载。
///
/// 网络层断网 / 超时提示不依赖具体页面 `context`，即使页面正在加载态或弹窗中也能弹出。
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// 断网 / 超时提示节流器：同类提示在 [cooldown] 内只弹一次，避免并发请求失败刷屏。
class NetworkFailureNotifier {
  NetworkFailureNotifier({
    this.cooldown = const Duration(seconds: 3),
    void Function(SnackBar snackBar)? showSnackBar,
  }) : _showSnackBar = showSnackBar ?? _defaultShowSnackBar;

  final Duration cooldown;
  final void Function(SnackBar snackBar) _showSnackBar;

  DateTime? _lastOfflineAt;
  DateTime? _lastTimeoutAt;

  /// 处理一次断网 / 超时异常并弹出提示；非断网异常忽略。
  void notify(BilibiliOfflineException error) {
    final now = DateTime.now();
    final last = error.isTimeout ? _lastTimeoutAt : _lastOfflineAt;
    if (last != null && now.difference(last) < cooldown) return;
    if (error.isTimeout) {
      _lastTimeoutAt = now;
    } else {
      _lastOfflineAt = now;
    }

    _showSnackBar(_buildSnackBar(error));
  }

  /// 展示一条普通操作结果提示（如「无法播放」「加载失败」），同样 3 秒节流。
  void notifyMessage(String message) {
    final now = DateTime.now();
    final last = _lastMessageAt;
    if (last != null && now.difference(last) < cooldown) return;
    _lastMessageAt = now;
    _showSnackBar(
      SnackBar(
        key: const ValueKey('action-message'),
        content: Row(
          children: [
            const Icon(Icons.info_outline_rounded, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  DateTime? _lastMessageAt;

  static void _defaultShowSnackBar(SnackBar snackBar) {
    // 纯 Dart 单测未初始化 WidgetsBinding 时安全跳过 UI 提示。
    try {
      WidgetsBinding.instance;
    } catch (_) {
      return;
    }
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(snackBar);
  }

  SnackBar _buildSnackBar(BilibiliOfflineException error) {
    return SnackBar(
      key: ValueKey(error.isTimeout ? 'network-timeout' : 'network-offline'),
      content: Row(
        children: [
          Icon(
            error.isTimeout ? Icons.timer_off_outlined : Icons.wifi_off_rounded,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(error.message)),
        ],
      ),
      duration: const Duration(seconds: 3),
    );
  }
}

/// 全局断网 / 超时提示实例（Dio 拦截器与各请求入口共用，保证跨请求节流）。
final NetworkFailureNotifier networkFailureNotifier = NetworkFailureNotifier();

/// 供纯 Dart 网络客户端调用的全局断网 / 超时回调（测试中可替换）。
void Function(BilibiliOfflineException error) reportNetworkOffline =
    networkFailureNotifier.notify;

/// 通用操作失败提示回调（如点击播放/入队失败），测试中可替换。
void Function(String message) reportActionMessage =
    networkFailureNotifier.notifyMessage;
