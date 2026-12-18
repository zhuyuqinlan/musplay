import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../platform/captcha_browser_solver.dart';
import 'auth_controller.dart';

/// 登录面板方式。
enum LoginMode { password, sms }

/// 登录面板状态。
class LoginFormState {
  const LoginFormState({
    this.mode = LoginMode.password,
    this.busy = false,
    this.sendingSms = false,
    this.smsCooldown = 0,
    this.captchaKey,
    this.errorMessage,
  });

  final LoginMode mode;
  final bool busy;
  final bool sendingSms;
  final int smsCooldown;
  final String? captchaKey;
  final String? errorMessage;

  LoginFormState copyWith({
    LoginMode? mode,
    bool? busy,
    bool? sendingSms,
    int? smsCooldown,
    String? captchaKey,
    String? errorMessage,
    bool clearError = false,
    bool clearCaptcha = false,
  }) {
    return LoginFormState(
      mode: mode ?? this.mode,
      busy: busy ?? this.busy,
      sendingSms: sendingSms ?? this.sendingSms,
      smsCooldown: smsCooldown ?? this.smsCooldown,
      captchaKey: clearCaptcha ? null : (captchaKey ?? this.captchaKey),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// 密码 / 短信登录控制器。
class LoginFormController extends Notifier<LoginFormState> {
  static final RegExp _phonePattern = RegExp(r'^1\d{10}$');
  Timer? _smsTimer;

  @override
  LoginFormState build() {
    ref.onDispose(_cancelTimer);
    return const LoginFormState();
  }

  void setMode(LoginMode mode) {
    if (state.mode == mode) return;
    state = state.copyWith(mode: mode, clearError: true);
  }

  Future<bool> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final account = username.trim();
    if (account.isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: '请输入账号和密码');
      return false;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .loginWithPassword(username: account, password: password);
      await ref.read(authControllerProvider.notifier).refresh();
      final auth = ref.read(authControllerProvider).value;
      if (auth is! AuthLoggedIn) {
        state = state.copyWith(busy: false, errorMessage: '登录状态校验失败，请稍后重试');
        return false;
      }
      state = state.copyWith(busy: false, clearError: true);
      return true;
    } catch (error) {
      state = state.copyWith(busy: false, errorMessage: errorMessageFor(error));
      return false;
    }
  }

  Future<void> sendSmsCode(String phone) async {
    final value = phone.trim();
    if (!_phonePattern.hasMatch(value)) {
      state = state.copyWith(errorMessage: '请输入正确的 11 位手机号');
      return;
    }
    if (state.sendingSms || state.smsCooldown > 0) return;
    state = state.copyWith(sendingSms: true, clearError: true);
    try {
      final repository = ref.read(authRepositoryProvider);
      final captcha = await repository.requestCaptcha();
      final solution = await ref
          .read(captchaBrowserSolverProvider)
          .solve(captcha);
      if (solution == null) {
        state = state.copyWith(sendingSms: false);
        return;
      }
      final result = await repository.sendSmsCode(value, solution);
      state = state.copyWith(
        sendingSms: false,
        captchaKey: result.captchaKey,
        smsCooldown: 60,
      );
      _startCooldown();
    } catch (error) {
      state = state.copyWith(
        sendingSms: false,
        errorMessage: error is StateError
            ? error.message
            : errorMessageFor(error),
      );
    }
  }

  Future<bool> loginWithSms({
    required String phone,
    required String code,
  }) async {
    final tel = phone.trim();
    final smsCode = code.trim();
    final captchaKey = state.captchaKey;
    if (!_phonePattern.hasMatch(tel)) {
      state = state.copyWith(errorMessage: '请输入正确的 11 位手机号');
      return false;
    }
    if (smsCode.isEmpty) {
      state = state.copyWith(errorMessage: '请输入短信验证码');
      return false;
    }
    if (captchaKey == null || captchaKey.isEmpty) {
      state = state.copyWith(errorMessage: '请先获取短信验证码');
      return false;
    }
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .loginWithSms(phone: tel, code: smsCode, captchaKey: captchaKey);
      await ref.read(authControllerProvider.notifier).refresh();
      final auth = ref.read(authControllerProvider).value;
      if (auth is! AuthLoggedIn) {
        state = state.copyWith(busy: false, errorMessage: '登录状态校验失败，请稍后重试');
        return false;
      }
      state = state.copyWith(busy: false, clearError: true);
      return true;
    } catch (error) {
      state = state.copyWith(busy: false, errorMessage: errorMessageFor(error));
      return false;
    }
  }

  void _startCooldown() {
    _cancelTimer();
    _smsTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = state.smsCooldown - 1;
      if (next <= 0) {
        timer.cancel();
        _smsTimer = null;
        state = state.copyWith(smsCooldown: 0);
      } else {
        state = state.copyWith(smsCooldown: next);
      }
    });
  }

  void _cancelTimer() {
    _smsTimer?.cancel();
    _smsTimer = null;
  }
}

final loginFormControllerProvider =
    NotifierProvider.autoDispose<LoginFormController, LoginFormState>(
      LoginFormController.new,
    );
