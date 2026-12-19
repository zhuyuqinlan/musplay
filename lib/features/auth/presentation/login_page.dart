import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../data/models/auth_state.dart';
import '../application/auth_controller.dart';
import '../application/qr_login_controller.dart';
import '../application/qr_login_state.dart';

bool get _isDesktopPlatform =>
    defaultTargetPlatform == TargetPlatform.linux ||
    defaultTargetPlatform == TargetPlatform.windows;

/// 打开登录入口：桌面端弹出扫码登录弹窗，移动端进入扫码登录页。
Future<void> openLogin(BuildContext context) {
  if (_isDesktopPlatform) return showLoginDialog(context);
  return context.push('/login');
}

/// 桌面端扫码登录弹窗。
Future<void> showLoginDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space5,
            AppTokens.space3,
            AppTokens.space3,
            AppTokens.space5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    '扫码登录',
                    style: Theme.of(dialogContext).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(dialogContext).maybePop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.space2),
              _QrLoginContent(
                onSuccess: () => Navigator.of(dialogContext).maybePop(),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 移动端扫码登录页：仅提供二维码扫码登录。
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/search');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppTokens.space5),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '扫码登录',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppTokens.space4),
                      _QrLoginContent(
                        onSuccess: () => _close(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: AppTokens.space1,
              right: AppTokens.space1,
              child: IconButton(
                tooltip: '关闭',
                onPressed: () => _close(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 扫码登录主体：启动二维码轮询并在登录成功后回调。
class _QrLoginContent extends ConsumerStatefulWidget {
  const _QrLoginContent({required this.onSuccess});

  final VoidCallback onSuccess;

  @override
  ConsumerState<_QrLoginContent> createState() => _QrLoginContentState();
}

class _QrLoginContentState extends ConsumerState<_QrLoginContent> {
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(qrLoginControllerProvider.notifier).start();
    });
  }

  void _handleAuth(AuthState auth) {
    if (auth is! AuthLoggedIn || _closing) return;
    _closing = true;
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      widget.onSuccess();
    });
  }

  @override
  Widget build(BuildContext context) {
    final qrState = ref.watch(qrLoginControllerProvider);
    final compact = MediaQuery.sizeOf(context).width < 480;

    ref.listen<AsyncValue<AuthState>>(authControllerProvider, (previous, next) {
      final auth = next.value;
      if (auth == null) return;
      _handleAuth(auth);
    });

    return _QrLoginSection(
      state: qrState,
      compact: compact,
      onRefresh: () => ref.read(qrLoginControllerProvider.notifier).start(),
    );
  }
}

class _QrLoginSection extends StatelessWidget {
  const _QrLoginSection({
    required this.state,
    required this.compact,
    required this.onRefresh,
  });

  final QrLoginState state;
  final bool compact;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final qrSize = compact ? 144.0 : 160.0;
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontSize: 13,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _QrPanel(state: state, size: qrSize),
        const SizedBox(height: AppTokens.space4),
        Text(
          '使用哔哩哔哩客户端扫码登录',
          textAlign: TextAlign.center,
          style: hintStyle,
        ),
        if (state.stage == QrLoginStage.expired ||
            state.stage == QrLoginStage.error) ...[
          const SizedBox(height: AppTokens.space2),
          Text(
            state.message ??
                (state.stage == QrLoginStage.expired
                    ? '二维码已失效，请刷新后重试'
                    : '二维码获取失败，请刷新后重试'),
            textAlign: TextAlign.center,
            style: hintStyle?.copyWith(
              color: state.stage == QrLoginStage.error
                  ? colorScheme.error
                  : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('刷新二维码'),
          ),
        ],
      ],
    );
  }
}

class _QrPanel extends StatelessWidget {
  const _QrPanel({required this.state, required this.size});

  final QrLoginState state;
  final double size;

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
          width: size,
          height: size,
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
            QrImageView(
              data: state.qrUrl ?? '',
              size: size,
              backgroundColor: colorScheme.surfaceContainerLowest,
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
            if (scanned)
              Container(
                width: size,
                height: size,
                color: colorScheme.surfaceContainerLowest.withValues(
                  alpha: 0.88,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 40,
                      color: appColors.success,
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Text('已扫码', style: theme.textTheme.titleSmall),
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
        content = _QrStatusBox(
          size: size,
          icon: Icons.timer_off_outlined,
          iconColor: colorScheme.onSurfaceVariant,
          title: '二维码已失效',
          description: '点击下方按钮重新获取',
        );
      case QrLoginStage.error:
        content = _QrStatusBox(
          size: size,
          icon: Icons.error_outline_rounded,
          iconColor: colorScheme.error,
          title: '二维码获取失败',
          description: state.message ?? '请检查网络后重试',
        );
      case QrLoginStage.success:
        content = _QrStatusBox(
          size: size,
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
      child: Container(
        key: ValueKey('${state.stage}-${state.qrUrl}'),
        width: size + 24,
        height: size + 24,
        padding: const EdgeInsets.all(AppTokens.space3),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        alignment: Alignment.center,
        child: content,
      ),
    );
  }
}

class _QrStatusBox extends StatelessWidget {
  const _QrStatusBox({
    required this.size,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final double size;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 38, color: iconColor),
          const SizedBox(height: AppTokens.space2),
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppTokens.space1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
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
