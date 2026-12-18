import '../../core/constants/bilibili_constants.dart';
import '../../core/network/bilibili_api_client.dart';
import '../../core/network/bilibili_app_signer.dart';
import '../../core/network/bilibili_exception.dart';
import '../../core/network/cookie_store.dart';
import '../../core/utils/rsa_public_key.dart';
import '../models/json_utils.dart';
import '../models/login_result.dart';
import '../models/qr_login.dart';

/// 账号相关接口：二维码 / 密码 / 短信登录与用户信息。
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
  Future<Map<String, dynamic>> fetchNavRaw() =>
      _client.getRawJson('${BilibiliConstants.apiBase}/x/web-interface/nav');

  /// 账号密码登录（走 Android 客户端接口，避免官网 Web 登录强制极验）。
  Future<PasswordLoginResult> loginByPassword({
    required String username,
    required String password,
  }) async {
    final keyResponse = await _client.getRawJson(
      '${BilibiliConstants.passportBase}/x/passport-login/web/key',
    );
    final keyCode = asInt(keyResponse['code']);
    if (keyCode != 0) {
      throw BilibiliException.fromApi(
        keyCode,
        asString(keyResponse['message']),
      );
    }
    final keyData = keyResponse['data'];
    if (keyData is! Map) {
      throw const BilibiliParseException('登录公钥接口返回格式异常');
    }
    final keyMap = Map<String, dynamic>.from(keyData);
    final hash = asString(keyMap['hash']);
    final publicKey = asString(keyMap['key']);
    if (hash.isEmpty || publicKey.isEmpty) {
      throw const BilibiliParseException('登录公钥数据不完整');
    }
    final encryptedPassword = rsaEncryptPkcs1v15('$hash$password', publicKey);

    final payload = <String, Object?>{
      'appkey': BilibiliConstants.loginAppKey,
      'build': BilibiliConstants.loginBuild,
      'captcha': '',
      'challenge': '',
      'channel': 'bili',
      'device': 'phone',
      'mobi_app': 'android',
      'password': encryptedPassword,
      'permission': 'ALL',
      'platform': 'android',
      'seccode': '',
      'subid': 1,
      'ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'username': username.trim(),
      'validate': '',
    };
    payload['sign'] = signBilibiliAppParams(
      payload,
      BilibiliConstants.loginAppSecret,
    );

    final response = await _client.postFormRawJson(
      '${BilibiliConstants.passportBase}/x/passport-login/oauth2/login',
      data: payload,
      includeCsrf: false,
      headers: const {'App-Key': 'android64'},
    );
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    final data = response['data'];
    if (data is! Map) {
      throw const BilibiliParseException('密码登录返回格式异常');
    }
    final dataMap = Map<String, dynamic>.from(data);
    final status = asInt(dataMap['status']);
    if (status != 0) {
      final message = asString(dataMap['message']);
      throw BilibiliApiException(
        message.isEmpty ? '本次登录需要额外验证，请使用扫码登录' : message,
      );
    }

    final cookieInfo = dataMap['cookie_info'];
    if (cookieInfo is Map) {
      final cookies = cookieInfo['cookies'];
      if (cookies is List) {
        for (final raw in cookies) {
          if (raw is! Map) continue;
          final name = asString(raw['name']);
          final value = asString(raw['value']);
          if (name.isEmpty || value.isEmpty) continue;
          await _client.cookieStore.setCookie(
            name,
            value,
            domain: 'bilibili.com',
            hostOnly: false,
          );
        }
      }
    }
    if (!_client.cookieStore.hasSessionCookie) {
      throw const BilibiliParseException('登录成功但未返回有效 Cookie，请重试');
    }

    String? refreshToken;
    final tokenInfo = dataMap['token_info'];
    if (tokenInfo is Map) {
      final token = asString(tokenInfo['refresh_token']);
      if (token.isNotEmpty) refreshToken = token;
    }
    return PasswordLoginResult(refreshToken: refreshToken);
  }

  /// 申请 Bilibili 极验人机验证参数。
  Future<BilibiliCaptcha> requestCaptcha() async {
    final data = await _client.getData(
      '${BilibiliConstants.passportBase}/x/passport-login/captcha',
      query: const {'source': 'main_web'},
    );
    if (data is! Map) {
      throw const BilibiliParseException('人机验证接口返回格式异常');
    }
    final map = Map<String, dynamic>.from(data);
    final token = asString(map['token']);
    final geetest = map['geetest'];
    if (token.isEmpty || geetest is! Map) {
      throw const BilibiliParseException('人机验证参数不完整');
    }
    final geeMap = Map<String, dynamic>.from(geetest);
    final gt = asString(geeMap['gt']);
    final challenge = asString(geeMap['challenge']);
    if (gt.isEmpty || challenge.isEmpty) {
      throw const BilibiliParseException('极验参数不完整');
    }
    return BilibiliCaptcha(token: token, gt: gt, challenge: challenge);
  }

  /// 发送短信登录验证码（携带 B 站极验验证结果）。
  Future<SmsCodeResult> sendSmsCode(
    String phone,
    BilibiliCaptchaSolution solution,
  ) async {
    final response = await _client.postFormRawJson(
      '${BilibiliConstants.passportBase}/x/passport-login/web/sms/send',
      data: {
        'cid': 1,
        'tel': phone.trim(),
        'source': 'main_web',
        'token': solution.token,
        'challenge': solution.challenge,
        'validate': solution.validate,
        'seccode': solution.seccode,
      },
      includeCsrf: false,
    );
    final code = asInt(response['code']);
    if (code != 0) {
      if (code == -105 || code == 2406) {
        throw const BilibiliApiException('人机验证失败，请重试');
      }
      if (code == -352) {
        throw const BilibiliRiskControlException('请求校验失败，请稍后重试', code: -352);
      }
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    final data = response['data'];
    final dataMap = data is Map ? Map<String, dynamic>.from(data) : const {};
    final captchaKey = asString(dataMap['captcha_key']);
    final recaptchaUrl = asString(dataMap['recaptcha_url']);
    if (captchaKey.isEmpty) {
      throw const BilibiliApiException('人机验证失败，请重试');
    }
    return SmsCodeResult(
      captchaKey: captchaKey,
      recaptchaUrl: recaptchaUrl.isEmpty ? null : recaptchaUrl,
    );
  }

  /// 使用手机号与短信验证码登录。
  Future<void> loginBySms({
    required String phone,
    required String code,
    required String captchaKey,
  }) async {
    final response = await _client.postFormRawJson(
      '${BilibiliConstants.passportBase}/x/passport-login/web/login/sms',
      data: {
        'cid': 1,
        'tel': phone.trim(),
        'code': code.trim(),
        'source': 'main_web',
        'captcha_key': captchaKey,
        'keep': true,
      },
      includeCsrf: false,
    );
    final resultCode = asInt(response['code']);
    if (resultCode != 0) {
      throw BilibiliException.fromApi(
        resultCode,
        asString(response['message']),
      );
    }
    if (!_client.cookieStore.hasSessionCookie) {
      throw const BilibiliParseException('登录成功但未返回有效 Cookie，请重试');
    }
  }

  /// 登录后补充 `buvid3` / `buvid4`。
  Future<void> ensureBuvid() => _client.ensureBuvid();
}
