/// Bilibili 请求相关常量。
class BilibiliConstants {
  const BilibiliConstants._();

  static const String apiBase = 'https://api.bilibili.com';
  static const String passportBase = 'https://passport.bilibili.com';

  /// Bilibili 官网搜索候选词接口域名。
  static const String suggestBase = 'https://s.search.bilibili.com';

  /// 使用常见浏览器 UA，避免触发风控；登录设备名也会显示为该 UA。
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String referer = 'https://www.bilibili.com/';
  static const String origin = 'https://www.bilibili.com';

  /// 拉取音频流 CDN 时必须携带的请求头。
  static Map<String, String> get streamHeaders => const {
    'Referer': referer,
    'User-Agent': userAgent,
  };

  /// Web / Android 密码登录使用的应用凭据。
  static const String loginAppKey = '783bbb7264451d82';
  static const String loginAppSecret = '2653583c8873dea268ab9386918b1d65';
  static const int loginBuild = 6270200;
}
