import 'json_utils.dart';

/// 二维码登录申请结果。
class QrCodeInfo {
  const QrCodeInfo({required this.url, required this.qrcodeKey});

  final String url;
  final String qrcodeKey;

  factory QrCodeInfo.fromData(Map<String, dynamic> data) {
    return QrCodeInfo(
      url: asString(data['url']),
      qrcodeKey: asString(data['qrcode_key']),
    );
  }
}

/// 扫码轮询状态。
enum QrPollStatus {
  success,
  expired,
  scannedNotConfirmed,
  notScanned,
  unknown,
}

/// 扫码轮询结果。
class QrLoginPollResult {
  const QrLoginPollResult({
    required this.status,
    required this.message,
    this.refreshToken,
    this.loginUrl,
  });

  final QrPollStatus status;
  final String message;
  final String? refreshToken;
  final String? loginUrl;

  factory QrLoginPollResult.fromData(Map<String, dynamic> data) {
    final code = asInt(data['code']);
    final status = switch (code) {
      0 => QrPollStatus.success,
      86038 => QrPollStatus.expired,
      86090 => QrPollStatus.scannedNotConfirmed,
      86101 => QrPollStatus.notScanned,
      _ => QrPollStatus.unknown,
    };
    final refresh = asString(data['refresh_token']);
    final url = asString(data['url']);
    return QrLoginPollResult(
      status: status,
      message: asString(data['message']),
      refreshToken: refresh.isEmpty ? null : refresh,
      loginUrl: url.isEmpty ? null : url,
    );
  }
}
