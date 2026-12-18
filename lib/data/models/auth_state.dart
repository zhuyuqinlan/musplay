import 'bilibili_user.dart';

/// 账号登录状态。
sealed class AuthState {
  const AuthState();
}

/// 尚未完成初始化。
final class AuthUnknown extends AuthState {
  const AuthUnknown();
}

/// 未登录。
final class AuthLoggedOut extends AuthState {
  const AuthLoggedOut();
}

/// 已登录。
final class AuthLoggedIn extends AuthState {
  const AuthLoggedIn(this.user);

  final BilibiliUser user;
}

/// 本地存在 Cookie 但已失效，需要重新登录。
final class AuthExpired extends AuthState {
  const AuthExpired();
}
