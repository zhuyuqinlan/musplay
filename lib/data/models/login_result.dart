/// 密码登录结果。
class PasswordLoginResult {
  const PasswordLoginResult({this.refreshToken});

  final String? refreshToken;
}

/// 发送短信验证码结果。
class SmsCodeResult {
  const SmsCodeResult({required this.captchaKey, this.recaptchaUrl});

  final String captchaKey;
  final String? recaptchaUrl;

  bool get requiresVerification =>
      captchaKey.isEmpty && recaptchaUrl != null && recaptchaUrl!.isNotEmpty;
}

/// Bilibili 极验人机验证参数。
class BilibiliCaptcha {
  const BilibiliCaptcha({
    required this.token,
    required this.gt,
    required this.challenge,
  });

  final String token;
  final String gt;
  final String challenge;
}

/// 用户在 B 站极验页面完成后回传的验证结果。
class BilibiliCaptchaSolution {
  const BilibiliCaptchaSolution({
    required this.token,
    required this.challenge,
    required this.validate,
    required this.seccode,
  });

  final String token;
  final String challenge;
  final String validate;
  final String seccode;
}
