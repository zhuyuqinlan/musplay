import '../../core/constants/bilibili_constants.dart';
import '../../core/network/bilibili_api_client.dart';
import '../../core/network/bilibili_exception.dart';
import '../../core/network/cookie_store.dart';
import '../models/json_utils.dart';
import '../models/qr_login.dart';

/// 账号相关接口：二维码登录与用户信息。
class AuthApi {
  AuthApi(this._client);

  final BilibiliApiClient _client;

  CookieStore get cookieStore => _client.cookieStore;

  /// 申请登录二维码。
  Future<QrCodeInfo> generateQrCode() async {
    final data = await _client.getData(
      '${BilibiliConstants.passportBase}/x/passport-login/web/qrcode/generate',
    );
    if (data is! Map) {
      throw const BilibiliParseException('二维码接口返回格式异常');
    }
    final info = QrCodeInfo.fromData(Map<String, dynamic>.from(data));
    if (info.url.isEmpty || info.qrcodeKey.isEmpty) {
      throw const BilibiliParseException('二维码接口未返回有效数据');
    }
    return info;
  }

  /// 轮询扫码状态。
  ///
  /// 轮询的业务状态位于 `data.code`（0 / 86038 / 86090 / 86101），不能按通用错误码处理。
  Future<QrLoginPollResult> pollQrCode(String qrcodeKey) async {
    final response = await _client.getRawJson(
      '${BilibiliConstants.passportBase}/x/passport-login/web/qrcode/poll',
      query: {'qrcode_key': qrcodeKey},
    );
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    final data = response['data'];
    if (data is! Map) {
      throw const BilibiliParseException('扫码状态接口返回格式异常');
    }
    final result = QrLoginPollResult.fromData(Map<String, dynamic>.from(data));
    if (result.status == QrPollStatus.success && result.loginUrl != null) {
      await _client.applyLoginCookiesFromUrl(result.loginUrl!);
    }
    return result;
  }

  /// 获取 nav 原始响应（未登录时 `code == -101`，但 `data.wbi_img` 仍存在）。
  Future<Map<String, dynamic>> fetchNavRaw() => _client.getRawJson(
        '${BilibiliConstants.apiBase}/x/web-interface/nav',
      );

  /// 登录后补充 `buvid3` / `buvid4`。
  Future<void> ensureBuvid() => _client.ensureBuvid();
}
