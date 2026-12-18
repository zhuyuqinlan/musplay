import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_tokens.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/bilibili_constants.dart';
import '../../core/utils/breakpoints.dart';
import '../../data/models/auth_state.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/logout_confirm.dart';
import '../../features/player/presentation/widgets/player_bar.dart';
import '../navigation/app_destination.dart';

/// 应用外壳：桌面端为侧边栏 + 内容区 + 底部播放栏，移动端为底部导航。
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (AppBreakpoints.isCompact(constraints.maxWidth)) {
          return _MobileShell(navigationShell: navigationShell);
        }
        return _DesktopShell(navigationShell: navigationShell);
      },
    );
  }
}

class _DesktopShell extends StatelessWidget {
  const _DesktopShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(navigationShell: navigationShell),
          VerticalDivider(
            width: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(child: navigationShell),
                const PlayerBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    return Container(
      width: AppTokens.sidebarWidth,
      color: appColors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space6,
                AppTokens.space5,
                AppTokens.space5,
              ),
              child: Row(
                children: [
                  // 品牌标识：强调色实底，不用渐变。
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: appColors.accent,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      color: appColors.onAccent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConstants.appName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Text(
                          'Bilibili 音频播放器',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                ),
                children: [
                  for (final destination in AppDestination.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTokens.space1),
                      child: _SidebarItem(
                        destination: destination,
                        selected:
                            navigationShell.currentIndex == destination.index,
                        onTap: () => navigationShell.goBranch(
                          destination.index,
                          initialLocation:
                              navigationShell.currentIndex == destination.index,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _AccountFooter(
              onOpenAccount: () => navigationShell.goBranch(
                AppDestination.settings.index,
                initialLocation:
                    navigationShell.currentIndex == AppDestination.settings.index,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space1,
                AppTokens.space5,
                AppTokens.space4,
              ),
              child: Text(
                'v${AppConstants.appVersion} · 阶段 2',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AppDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    // 选中态：强调色实底 + 白色图标，单选明确；未选中为中性色。
    final foreground = selected
        ? appColors.onAccent
        : colorScheme.onSurfaceVariant;
    final background = selected ? appColors.accent : Colors.transparent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        hoverColor: appColors.hover,
        highlightColor: appColors.hover,
        child: AnimatedContainer(
          duration: AppTokens.durationBase,
          curve: AppTokens.curveEnter,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: 11,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: AppTokens.durationFast,
                switchInCurve: AppTokens.curveEnter,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  selected ? destination.selectedIcon : destination.icon,
                  key: ValueKey(selected),
                  size: 22,
                  color: foreground,
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Text(
                  destination.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountFooter extends ConsumerWidget {
  const _AccountFooter({required this.onOpenAccount});

  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final authAsync = ref.watch(authControllerProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space3,
        0,
        AppTokens.space3,
        AppTokens.space2,
      ),
      child: authAsync.when(
        loading: () => const _AccountTile(
          icon: Icons.account_circle_outlined,
          title: '检查登录状态…',
          trailing: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (error, stackTrace) => _AccountTile(
          icon: Icons.error_outline_rounded,
          title: '登录状态获取失败',
          trailing: IconButton(
            tooltip: '重试',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded, size: 18),
          ),
        ),
        data: (auth) => switch (auth) {
          AuthLoggedIn(:final user) => Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onOpenAccount,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space2,
                    AppTokens.space2,
                    0,
                    AppTokens.space2,
                  ),
                  child: Row(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: _AccountAvatar(
                            url: user.face,
                            colorScheme: colorScheme,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.uname,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '已登录',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '退出登录',
                        onPressed: () => confirmLogoutDialog(context, ref),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          AuthExpired() => _AccountTile(
              icon: Icons.lock_clock_outlined,
              title: '登录已过期',
              actionLabel: '重新登录',
              onAction: () => context.push('/login'),
            ),
          AuthUnknown() || AuthLoggedOut() => _AccountTile(
              icon: Icons.account_circle_outlined,
              title: '未登录',
              actionLabel: '登录',
              onAction: () => context.push('/login'),
            ),
        },
      ),
    );
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({required this.url, required this.colorScheme});

  final String url;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: colorScheme.secondaryContainer,
      child: Icon(
        Icons.person_rounded,
        size: 18,
        color: colorScheme.onSecondaryContainer,
      ),
    );
    if (url.isEmpty) return fallback;
    return Image.network(
      url,
      fit: BoxFit.cover,
      headers: BilibiliConstants.streamHeaders,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: actionLabel == null ? null : onAction,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              ?trailing,
              if (actionLabel != null)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: Text(actionLabel!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileShell extends StatelessWidget {
  const _MobileShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final primary = AppDestination.primaryDestinations;
    final selectedIndex = primary.indexWhere(
      (destination) => destination.index == navigationShell.currentIndex,
    );

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
        onDestinationSelected: (index) {
          final destination = primary[index];
          navigationShell.goBranch(
            destination.index,
            initialLocation: navigationShell.currentIndex == destination.index,
          );
        },
        destinations: [
          for (final destination in primary)
            NavigationDestination(
              icon: Icon(destination.icon),
              selectedIcon: Icon(destination.selectedIcon),
              label: destination.label,
            ),
        ],
      ),
    );
  }
}
