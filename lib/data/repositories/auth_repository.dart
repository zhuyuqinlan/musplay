import 'dart:async';
import 'dart:convert';

import '../../core/network/bilibili_exception.dart';
import '../../core/storage/secure_store.dart';
import '../models/auth_state.dart';
import '../models/bilibili_user.dart';
import '../models/json_utils.dart';
import '../models/login_result.dart';
import '../models/qr_login.dart';
import '../services/auth_api.dart';

/// 账号仓库：登录态恢复、二维码 / 密码 / 短信登录与退出。
class AuthRepository {
  AuthRepository({required this.api, required this.secureStore});

  static const String _refreshTokenKey = 'bilibili.refresh_token';
  static const String _cachedUserKey = 'bilibili.cached_user';

  final AuthApi api;
  final SecureKeyValueStore secureStore;

  /// 从本地 Cookie 恢复登录态，并通过 nav 接口校验。
  ///
  /// 断网时回退到上次成功登录保存的用户资料，便于离线查看收藏夹缓存。
  Future<AuthState> restoreSession() async {
    return _restoreSession().timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw const BilibiliOfflineException(
        BilibiliOfflineException.timeoutMessage,
        isTimeout: true,
      ),
    );
  }

  Future<AuthState> _restoreSession() async {
    final cookieStore = api.cookieStore;
    await cookieStore.ensureLoaded();
    if (!cookieStore.hasSessionCookie) return const AuthLoggedOut();

    final Map<String, dynamic> response;
    try {
      response = await api.fetchNavRaw();
    } on BilibiliNetworkException {
      final cached = await _readCachedUser();
      if (cached != null) return AuthLoggedIn(cached);
      rethrow;
    } on TimeoutException {
      final cached = await _readCachedUser();
      if (cached != null) return AuthLoggedIn(cached);
      throw const BilibiliOfflineException(
        BilibiliOfflineException.timeoutMessage,
        isTimeout: true,
      );
    }
    final code = asInt(response['code']);
    final data = response['data'];

    if (code == 0 && data is Map) {
      final map = Map<String, dynamic>.from(data);
      if (map['isLogin'] == true) {
        final user = BilibiliUser.fromNavData(map);
        await _saveCachedUser(user);
        return AuthLoggedIn(user);
      }
      await _clearCachedUser();
      return const AuthLoggedOut();
    }
    if (code == -101) return const AuthExpired();
    throw BilibiliException.fromApi(code, asString(response['message']));
  }

  Future<void> _saveCachedUser(BilibiliUser user) async {
    try {
      await secureStore.write(_cachedUserKey, jsonEncode(user.toJson()));
    } catch (_) {
      // 安全存储不可用时忽略缓存，不影响登录
    }
  }

  Future<BilibiliUser?> _readCachedUser() async {
    try {
      final raw = await secureStore.read(_cachedUserKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return BilibiliUser.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearCachedUser() async {
    try {
      await secureStore.delete(_cachedUserKey);
    } catch (_) {
      // 忽略删除失败
    }
  }

  Future<QrCodeInfo> startQrLogin() => api.generateQrCode();

  /// 轮询扫码状态；登录成功时保存 refresh_token 并补充 buvid。
  Future<QrLoginPollResult> pollQrLogin(String qrcodeKey) async {
    final result = await api.pollQrCode(qrcodeKey);
    if (result.status == QrPollStatus.success) {
      await _saveRefreshToken(result.refreshToken);
      await api.ensureBuvid();
    }
    return result;
  }

  /// 账号密码登录；成功后保存 refresh_token 并补充 buvid。
  Future<void> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final result = await api.loginByPassword(
      username: username,
      password: password,
    );
    await _saveRefreshToken(result.refreshToken);
    await api.ensureBuvid();
  }

  Future<BilibiliCaptcha> requestCaptcha() => api.requestCaptcha();

  Future<SmsCodeResult> sendSmsCode(
    String phone,
    BilibiliCaptchaSolution solution,
  ) => api.sendSmsCode(phone, solution);

  /// 短信验证码登录；成功后补充 buvid。
  Future<void> loginWithSms({
    required String phone,
    required String code,
    required String captchaKey,
  }) async {
    await api.loginBySms(phone: phone, code: code, captchaKey: captchaKey);
    await api.ensureBuvid();
  }

  Future<void> _saveRefreshToken(String? refreshToken) async {
    if (refreshToken == null || refreshToken.isEmpty) return;
    try {
      await secureStore.write(_refreshTokenKey, refreshToken);
    } catch (_) {
      // 安全存储不可用时忽略，不影响本次登录
    }
  }

  Future<void> logout() async {
    await api.cookieStore.clear();
    try {
      await secureStore.delete(_refreshTokenKey);
    } catch (_) {
      // 忽略安全存储删除失败
    }
    await _clearCachedUser();
  }

  bool get persistenceAvailable => api.cookieStore.persistenceAvailable;
}
