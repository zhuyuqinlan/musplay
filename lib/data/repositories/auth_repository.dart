import '../../core/network/bilibili_exception.dart';
import '../../core/storage/secure_store.dart';
import '../models/auth_state.dart';
import '../models/bilibili_user.dart';
import '../models/json_utils.dart';
import '../models/qr_login.dart';
import '../services/auth_api.dart';

/// 账号仓库：登录态恢复、二维码登录与退出。
class AuthRepository {
  AuthRepository({
    required this.api,
    required this.secureStore,
  });

  static const String _refreshTokenKey = 'bilibili.refresh_token';

  final AuthApi api;
  final SecureKeyValueStore secureStore;

  /// 从本地 Cookie 恢复登录态，并通过 nav 接口校验。
  Future<AuthState> restoreSession() async {
    final cookieStore = api.cookieStore;
    await cookieStore.ensureLoaded();
    if (!cookieStore.hasSessionCookie) return const AuthLoggedOut();

    final response = await api.fetchNavRaw();
    final code = asInt(response['code']);
    final data = response['data'];

    if (code == 0 && data is Map) {
      final map = Map<String, dynamic>.from(data);
      if (map['isLogin'] == true) {
        return AuthLoggedIn(BilibiliUser.fromNavData(map));
      }
      return const AuthLoggedOut();
    }
    if (code == -101) return const AuthExpired();
    throw BilibiliException.fromApi(code, asString(response['message']));
  }

  Future<QrCodeInfo> startQrLogin() => api.generateQrCode();

  /// 轮询扫码状态；登录成功时保存 refresh_token 并补充 buvid。
  Future<QrLoginPollResult> pollQrLogin(String qrcodeKey) async {
    final result = await api.pollQrCode(qrcodeKey);
    if (result.status == QrPollStatus.success) {
      final refreshToken = result.refreshToken;
      if (refreshToken != null && refreshToken.isNotEmpty) {
        try {
          await secureStore.write(_refreshTokenKey, refreshToken);
        } catch (_) {
          // 安全存储不可用时忽略，不影响本次登录
        }
      }
      await api.ensureBuvid();
    }
    return result;
  }

  Future<void> logout() async {
    await api.cookieStore.clear();
    try {
      await secureStore.delete(_refreshTokenKey);
    } catch (_) {
      // 忽略安全存储删除失败
    }
  }

  bool get persistenceAvailable => api.cookieStore.persistenceAvailable;
}
