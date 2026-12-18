import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/models/auth_state.dart';
import '../application/auth_controller.dart';
import '../application/qr_login_controller.dart';
import '../application/qr_login_state.dart';

/// Bilibili 扫码登录页（独立于底部导航的全屏页面）。
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(qrLoginControllerProvider.notifier).start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final state = ref.watch(qrLoginControllerProvider);

    ref.listen<AsyncValue<AuthState>>(authControllerProvider, (previous, next) {
      final auth = next.value;
      if (auth is! AuthLoggedIn || _closing) return;
      _closing = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已登录 · ${auth.user.uname}')),
        );
      }
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        final router = GoRouter.of(this.context);
        if (router.canPop()) router.pop();
      });
    });

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space2,
                AppTokens.space2,
                AppTokens.space4,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                    tooltip: '返回',
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: AppTokens.space1),
                  Text(
                    '登录',
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space4,
                    vertical: AppTokens.space6,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: context.appColors.accent,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusLg,
                            ),
                          ),
                          child: Icon(
                            Icons.graphic_eq_rounded,
                            color: context.appColors.onAccent,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space4),
                        Text(
                          '扫码登录 Bilibili',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: AppTokens.space2),
                        Text(
                          '使用 Bilibili 手机客户端扫描二维码，在手机上确认后即可登录 ${AppConstants.appName}。',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: AppTokens.space6),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppTokens.space6,
                              AppTokens.space6,
                              AppTokens.space6,
                              AppTokens.space5,
                            ),
                            child: Column(
                              children: [
                                _QrPanel(state: state),
                                const SizedBox(height: AppTokens.space4),
                                AnimatedSwitcher(
                                  duration: AppTokens.durationBase,
                                  switchInCurve: AppTokens.curveEnter,
                                  switchOutCurve: AppTokens.curveExit,
                                  child: Text(
                                    state.message ?? '请使用 Bilibili 客户端扫码登录',
                                    key: ValueKey(
                                      state.message ?? state.stage,
                                    ),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: state.stage == QrLoginStage.error
                                          ? colorScheme.error
                                          : colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                if (state.isWaiting) ...[
                                  const SizedBox(height: AppTokens.space3),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusFull,
                                    ),
                                    child: const LinearProgressIndicator(
                                      minHeight: 2,
                                    ),
                                  ),
                                ],
                                if (state.stage == QrLoginStage.expired ||
                                    state.stage == QrLoginStage.error) ...[
                                  const SizedBox(height: AppTokens.space4),
                                  FilledButton.tonalIcon(
                                    onPressed: () => ref
                                        .read(qrLoginControllerProvider.notifier)
                                        .start(),
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('刷新二维码'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppTokens.space4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: AppTokens.space2),
                            Expanded(
                              child: Text(
                                '登录状态与 Cookie 将加密保存在本机安全存储中。'
                                '${AppConstants.appName} 不会绕过 Bilibili 的登录、会员权限或其他访问限制。',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrPanel extends StatelessWidget {
  const _QrPanel({required this.state});

  final QrLoginState state;

  static const double _qrSize = AppTokens.qrSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    Widget content;
    switch (state.stage) {
      case QrLoginStage.idle:
      case QrLoginStage.loading:
        content = SizedBox(
          width: _qrSize,
          height: _qrSize,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: AppTokens.space3),
                Text(
                  '正在生成二维码…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      case QrLoginStage.waiting:
      case QrLoginStage.scanned:
        final scanned = state.stage == QrLoginStage.scanned;
        content = Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: _qrSize + 24,
              height: _qrSize + 24,
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: appColors.qrQuietZone,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              ),
              child: QrImageView(
                data: state.qrUrl ?? '',
                size: _qrSize,
                backgroundColor: appColors.qrQuietZone,
                eyeStyle: QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: appColors.qrDarkModule,
                ),
                dataModuleStyle: QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: appColors.qrDarkModule,
                ),
                semanticsLabel: 'Bilibili 登录二维码',
              ),
            ),
            if (scanned)
              Container(
                width: _qrSize + 24,
                height: _qrSize + 24,
                decoration: BoxDecoration(
                  color: appColors.qrQuietZone.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 46,
                      color: appColors.success,
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Text('已扫码', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppTokens.space1),
                    Text(
                      '请在手机上确认登录',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case QrLoginStage.expired:
        content = _StatusBox(
          icon: Icons.timer_off_outlined,
          iconColor: colorScheme.onSurfaceVariant,
          title: '二维码已失效',
          description: '点击下方按钮重新获取二维码',
        );
      case QrLoginStage.error:
        content = _StatusBox(
          icon: Icons.error_outline_rounded,
          iconColor: colorScheme.error,
          title: '二维码获取失败',
          description: state.message ?? '请检查网络后重试',
        );
      case QrLoginStage.success:
        content = _StatusBox(
          icon: Icons.check_circle_rounded,
          iconColor: appColors.success,
          title: '登录成功',
          description: '正在同步账号信息…',
        );
    }

    return AnimatedSwitcher(
      duration: AppTokens.durationBase,
      switchInCurve: AppTokens.curveEnter,
      switchOutCurve: AppTokens.curveExit,
      child: KeyedSubtree(
        key: ValueKey('${state.stage}-${state.qrUrl}'),
        child: content,
      ),
    );
  }
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: AppTokens.qrSize + 24,
      height: AppTokens.qrSize + 24,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 44, color: iconColor),
          const SizedBox(height: AppTokens.space3),
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppTokens.space1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
