import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/qr_login.dart';
import 'auth_controller.dart';
import 'qr_login_state.dart';

/// 二维码登录状态机：申请二维码、每 2 秒轮询、180 秒超时，页面销毁时自动停止。
class QrLoginController extends Notifier<QrLoginState> {
  static const Duration pollInterval = Duration(seconds: 2);
  static const Duration qrTimeout = Duration(seconds: 180);

  Timer? _timer;
  int _generation = 0;
  bool _polling = false;
  DateTime? _startedAt;

  @override
  QrLoginState build() {
    ref.onDispose(_cancelTimer);
    return const QrLoginState.idle();
  }

  Future<void> start() async {
    _cancelTimer();
    final generation = ++_generation;
    _startedAt = DateTime.now();
    state = const QrLoginState.loading();
    try {
      final info = await ref.read(authRepositoryProvider).startQrLogin();
      if (generation != _generation) return;
      state = QrLoginState.waiting(qrUrl: info.url);
      _timer = Timer.periodic(
        pollInterval,
        (_) => _poll(generation, info.qrcodeKey),
      );
    } catch (error) {
      if (generation != _generation) return;
      state = QrLoginState.error(errorMessageFor(error));
    }
  }

  Future<void> _poll(int generation, String qrcodeKey) async {
    if (_polling || generation != _generation) return;
    final startedAt = _startedAt;
    if (startedAt != null && DateTime.now().difference(startedAt) > qrTimeout) {
      _cancelTimer();
      state = const QrLoginState.expired();
      return;
    }

    _polling = true;
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .pollQrLogin(qrcodeKey);
      if (generation != _generation) return;
      switch (result.status) {
        case QrPollStatus.success:
          _cancelTimer();
          state = const QrLoginState.success();
          await ref.read(authControllerProvider.notifier).refresh();
        case QrPollStatus.expired:
          _cancelTimer();
          state = const QrLoginState.expired();
        case QrPollStatus.scannedNotConfirmed:
          state = state.scanned('已扫码，请在手机上确认登录');
        case QrPollStatus.notScanned:
          break;
        case QrPollStatus.unknown:
          break;
      }
    } catch (error) {
      if (generation != _generation) return;
      _cancelTimer();
      state = QrLoginState.error(errorMessageFor(error));
    } finally {
      _polling = false;
    }
  }

  /// 取消当前轮询并回到初始状态。
  void cancel() {
    _generation++;
    _cancelTimer();
    state = const QrLoginState.idle();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }
}

final qrLoginControllerProvider =
    NotifierProvider.autoDispose<QrLoginController, QrLoginState>(
      QrLoginController.new,
    );
