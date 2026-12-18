import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../data/models/auth_state.dart';
import '../../../platform/external_url_launcher.dart';
import '../application/auth_controller.dart';
import '../application/login_form_controller.dart';
import '../application/qr_login_controller.dart';
import '../application/qr_login_state.dart';

/// 复刻 Bilibili 官网的登录面板：左侧扫码登录，右侧密码 / 短信登录。
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  static const Color _biliBlue = Color(0xFF00A1D6);

  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  bool _obscurePassword = true;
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
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _openExternal(String url) async {
    final opened = await ref.read(externalUrlLauncherProvider).open(url);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('无法打开链接，请稍后重试')));
  }

  void _showLoginFeedback(AuthState auth) {
    if (auth is! AuthLoggedIn || _closing) return;
    _closing = true;
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已登录 · ${auth.user.uname}')));
    }
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go('/home');
        }
        return;
      }
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final qrState = ref.watch(qrLoginControllerProvider);
    final formState = ref.watch(loginFormControllerProvider);
    final formController = ref.read(loginFormControllerProvider.notifier);
    final compact = MediaQuery.sizeOf(context).width < 860;

    ref.listen<AsyncValue<AuthState>>(authControllerProvider, (previous, next) {
      final auth = next.value;
      if (auth == null) return;
      _showLoginFeedback(auth);
    });

    final qrSection = _QrLoginSection(
      state: qrState,
      compact: compact,
      onRefresh: () => ref.read(qrLoginControllerProvider.notifier).start(),
      onOpenLink: _openExternal,
    );

    final formSection = _buildFormSection(
      context,
      theme,
      formState,
      formController,
    );

    final mainContent = compact
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              qrSection,
              const SizedBox(height: AppTokens.space8),
              formSection,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: qrSection),
              const SizedBox(width: AppTokens.space6),
              SizedBox(width: 402, child: formSection),
            ],
          );

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? AppTokens.space5 : AppTokens.space8,
                  AppTokens.space12,
                  compact ? AppTokens.space5 : AppTokens.space8,
                  AppTokens.space8,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      mainContent,
                      SizedBox(height: compact ? AppTokens.space8 : 36),
                      _AgreementFooter(onOpenLink: _openExternal),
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
                onPressed: _close,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormSection(
    BuildContext context,
    ThemeData theme,
    LoginFormState formState,
    LoginFormController formController,
  ) {
    final colorScheme = theme.colorScheme;
    final isPassword = formState.mode == LoginMode.password;
    final canSubmit = isPassword
        ? _accountController.text.trim().isNotEmpty &&
              _passwordController.text.isNotEmpty &&
              !formState.busy
        : _phoneController.text.trim().isNotEmpty &&
              _codeController.text.trim().isNotEmpty &&
              !formState.busy;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LoginModeTab(
              label: '密码登录',
              active: isPassword,
              color: _biliBlue,
              onTap: () => formController.setMode(LoginMode.password),
            ),
            Container(
              width: 1,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
              color: colorScheme.outlineVariant,
            ),
            _LoginModeTab(
              label: '短信登录',
              active: !isPassword,
              color: _biliBlue,
              onTap: () => formController.setMode(LoginMode.sms),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space6),
        if (isPassword)
          _FieldGroup(
            children: [
              _LabeledField(
                label: '账号',
                child: TextField(
                  controller: _accountController,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '请输入账号',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              _LabeledField(
                label: '密码',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      iconSize: 20,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      color: colorScheme.onSurfaceVariant,
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openExternal(
                        'https://passport.bilibili.com/pc/passport/findPassword',
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: _biliBlue,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('忘记密码？'),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => canSubmit
                      ? formController.loginWithPassword(
                          username: _accountController.text,
                          password: _passwordController.text,
                        )
                      : null,
                  decoration: const InputDecoration(
                    hintText: '请输入密码',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          )
        else
          _FieldGroup(
            children: [
              _LabeledField(
                label: '手机号',
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  maxLength: 11,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '请输入手机号',
                    counterText: '',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              _LabeledField(
                label: '验证码',
                trailing: TextButton(
                  onPressed: formState.sendingSms || formState.smsCooldown > 0
                      ? null
                      : () => formController.sendSmsCode(_phoneController.text),
                  style: TextButton.styleFrom(
                    foregroundColor: _biliBlue,
                    disabledForegroundColor: colorScheme.onSurfaceVariant,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    formState.sendingSms
                        ? '发送中…'
                        : formState.smsCooldown > 0
                        ? '${formState.smsCooldown}s'
                        : '获取验证码',
                  ),
                ),
                child: TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '请输入验证码',
                    counterText: '',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        if (formState.sendingSms) ...[
          const SizedBox(height: AppTokens.space2),
          Text(
            '请在浏览器中完成 B 站人机验证，完成后会自动发送验证码',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (formState.errorMessage != null) ...[
          const SizedBox(height: AppTokens.space2),
          Text(
            formState.errorMessage!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: AppTokens.space5),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _openExternal(
                  'https://passport.bilibili.com/register/phone.html',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(42),
                  foregroundColor: colorScheme.onSurface,
                  side: BorderSide(color: colorScheme.outlineVariant),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(fontSize: 14),
                ),
                child: const Text('没有账号立即注册'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: canSubmit
                    ? () async {
                        if (isPassword) {
                          await formController.loginWithPassword(
                            username: _accountController.text,
                            password: _passwordController.text,
                          );
                        } else {
                          await formController.loginWithSms(
                            phone: _phoneController.text,
                            code: _codeController.text,
                          );
                        }
                      }
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(42),
                  backgroundColor: _biliBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _biliBlue.withValues(alpha: 0.45),
                  disabledForegroundColor: Colors.white,
                  textStyle: const TextStyle(fontSize: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: formState.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('登录'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AgreementFooter extends StatelessWidget {
  const _AgreementFooter({required this.onOpenLink});

  final Future<void> Function(String url) onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const linkColor = Color(0xFF00A1D6);
    final linkStyle = TextButton.styleFrom(
      foregroundColor: linkColor,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      minimumSize: const Size(0, 26),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 12),
    );
    final textStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontSize: 12,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '未注册过哔哩哔哩的手机号，我们将自动帮你注册账号',
          textAlign: TextAlign.center,
          style: textStyle,
        ),
        const SizedBox(height: 2),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('登录即代表你同意', style: textStyle),
            TextButton(
              onPressed: () =>
                  onOpenLink('https://www.bilibili.com/protocal/licence.html'),
              style: linkStyle,
              child: const Text('用户协议'),
            ),
            Text('与', style: textStyle),
            TextButton(
              onPressed: () => onOpenLink(
                'https://www.bilibili.com/blackboard/privacy-pc.html',
              ),
              style: linkStyle,
              child: const Text('隐私政策'),
            ),
          ],
        ),
      ],
    );
  }
}

class _LoginModeTab extends StatelessWidget {
  const _LoginModeTab({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: theme.textTheme.titleMedium?.copyWith(
            color: active ? color : theme.colorScheme.onSurfaceVariant,
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _FieldGroup extends StatelessWidget {
  const _FieldGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
    this.trailing,
  });

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ),
            Expanded(child: child),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _QrLoginSection extends StatelessWidget {
  const _QrLoginSection({
    required this.state,
    required this.compact,
    required this.onRefresh,
    required this.onOpenLink,
  });

  final QrLoginState state;
  final bool compact;
  final VoidCallback onRefresh;
  final Future<void> Function(String url) onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final qrSize = compact ? 144.0 : 160.0;
    const linkColor = Color(0xFF00A1D6);
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurface,
      fontSize: 14,
      height: 1.5,
    );
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontSize: 12,
    );
    final linkStyle = TextButton.styleFrom(
      foregroundColor: linkColor,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      minimumSize: const Size(0, 28),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 14),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _QrPanel(state: state, size: qrSize),
        const SizedBox(height: AppTokens.space4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('使用手机', style: textStyle),
            TextButton(
              onPressed: () => onOpenLink('https://app.bilibili.com/'),
              style: linkStyle,
              child: const Text('哔哩哔哩客户端'),
            ),
          ],
        ),
        Text('扫码登录', style: textStyle),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('或', style: hintStyle),
            TextButton(
              onPressed: () => onOpenLink('https://app.bilibili.com/'),
              style: TextButton.styleFrom(
                foregroundColor: linkColor,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                minimumSize: const Size(0, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('扫码立即下载'),
            ),
          ],
        ),
        if (state.stage == QrLoginStage.expired ||
            state.stage == QrLoginStage.error) ...[
          const SizedBox(height: AppTokens.space2),
          Text(
            state.message ?? '二维码已失效，请刷新后重试',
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
