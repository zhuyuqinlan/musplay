/// 二维码登录流程阶段。
enum QrLoginStage { idle, loading, waiting, scanned, expired, success, error }

/// 二维码登录界面状态。
class QrLoginState {
  const QrLoginState._({
    required this.stage,
    this.qrUrl,
    this.message,
  });

  const QrLoginState.idle() : this._(stage: QrLoginStage.idle);

  const QrLoginState.loading() : this._(stage: QrLoginStage.loading);

  const QrLoginState.waiting({required String qrUrl})
      : this._(
          stage: QrLoginStage.waiting,
          qrUrl: qrUrl,
          message: '请使用 Bilibili 客户端扫码登录',
        );

  const QrLoginState.expired()
      : this._(
          stage: QrLoginStage.expired,
          message: '二维码已失效，请刷新后重试',
        );

  const QrLoginState.success()
      : this._(
          stage: QrLoginStage.success,
          message: '登录成功',
        );

  const QrLoginState.error(String message)
      : this._(stage: QrLoginStage.error, message: message);

  final QrLoginStage stage;
  final String? qrUrl;
  final String? message;

  QrLoginState scanned(String message) => QrLoginState._(
        stage: QrLoginStage.scanned,
        qrUrl: qrUrl,
        message: message,
      );

  bool get isWaiting =>
      stage == QrLoginStage.waiting || stage == QrLoginStage.scanned;
}
