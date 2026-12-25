import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/network/provider_retry.dart';
import '../../../core/utils/network_toast.dart';

import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';

/// 全局登录状态控制器。
class AuthController extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    try {
      return await ref.watch(authRepositoryProvider).restoreSession();
    } on BilibiliOfflineException catch (error) {
      reportNetworkOffline(error);
      rethrow;
    }
  }

  /// 重新校验本地登录态（登录成功后调用）。
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).restoreSession(),
    );
  }

  /// 退出登录并清除本地 Cookie。
  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AsyncData(AuthLoggedOut());
  }

  /// 标记登录已过期（例如接口返回 -101 时）。
  void markExpired() {
    state = const AsyncData(AuthExpired());
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
  retry: appProviderRetry,
);
