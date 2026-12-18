import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_tokens.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/bilibili_constants.dart';
import '../../core/utils/breakpoints.dart';
import '../../data/models/audio_stream.dart';
import '../../data/models/auth_state.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/logout_confirm.dart';
import '../../features/player/application/player_providers.dart';
import '../../features/player/domain/player_state.dart';
import '../../features/player/presentation/now_playing_page.dart';
import '../../features/player/presentation/player_binding.dart';
import '../../features/player/presentation/queue_panel.dart';
import '../../features/player/presentation/widgets/player_bar.dart';
import '../navigation/app_destination.dart';
import 'mini_player_controller.dart';
import 'mini_player_view.dart';

/// 应用外壳：桌面端为侧边栏 + 内容区 + 底部播放栏，移动端为底部导航。
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final miniPlayer = ref.watch(miniPlayerEnabledProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (AppBreakpoints.isCompact(constraints.maxWidth)) {
          return _MobileShell(navigationShell: navigationShell);
        }
        if (miniPlayer) return const MiniPlayerView();
        return _DesktopShell(navigationShell: navigationShell);
      },
    );
  }
}

/// 桌面外壳：侧边栏 + (内容区 / 全屏播放页 / 队列面板) + 播放栏。
///
/// 全屏播放页与队列面板都以 Stack 覆盖层的形式叠在内容区之上，
/// 播放栏始终可见可操作，关闭时视觉上「落回」播放栏。
class _DesktopShell extends ConsumerStatefulWidget {
  const _DesktopShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<_DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<_DesktopShell> {
  bool _fullscreenOpen = false;
  bool _queueOpen = false;

  void _openFullscreen() => setState(() => _fullscreenOpen = true);

  void _closeFullscreen() => setState(() => _fullscreenOpen = false);

  void _toggleQueue() => setState(() => _queueOpen = !_queueOpen);

  /// 点击侧边导航时收起歌曲详情页与队列面板，并回到对应页面。
  void _closeOverlaysForNavigation() {
    if (!_fullscreenOpen && !_queueOpen) return;
    setState(() {
      _fullscreenOpen = false;
      _queueOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // 监听播放状态：进入错误态时 SnackBar 提示；队列播放完毕回到空闲态时提示。
    ref.listen(playerStateProvider, (previous, next) {
      final prev = previous?.value;
      final state = next.value;
      if (state == null) return;
      if (state.hasError && !(prev?.hasError ?? false)) {
        _showSnackBar(state.errorMessage ?? '无法播放，请稍后重试');
      } else if (state.status == PlayerStatus.completed &&
          prev?.status != PlayerStatus.completed) {
        _showSnackBar('队列已播放完毕');
      }
    });

    // 覆盖层级（自下而上）：内容区 → 全屏播放页 → 点击遮罩 → 队列面板。
    // 队列面板位于最上层，这样在全屏播放页内点「队列」也能看到。
    final content = Stack(
      children: [
        widget.navigationShell,
        if (_fullscreenOpen)
          Positioned.fill(
            child: NowPlayingView(
              onClose: _closeFullscreen,
              onOpenQueue: _toggleQueue,
            ),
          ),
        if (_queueOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleQueue,
              child: const SizedBox.expand(),
            ),
          ),
        if (_queueOpen)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: AppTokens.queuePanelWidth,
            child: _QueuePanelSurface(
              onCleared: () {
                setState(() => _queueOpen = false);
                _showSnackBar('已清空队列');
              },
            ),
          ),
      ],
    );

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            navigationShell: widget.navigationShell,
            onCloseOverlay: _closeOverlaysForNavigation,
          ),
          VerticalDivider(
            width: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(child: content),
                _PlayerBarHost(
                  onOpenFullscreen: _openFullscreen,
                  onOpenQueue: _toggleQueue,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 播放器相关的提示悬浮在播放栏上方，避免遮挡播放控制。
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          margin: const EdgeInsets.fromLTRB(
            16,
            0,
            16,
            AppTokens.playerBarHeight + 12,
          ),
        ),
      );
  }
}

/// 桌面右侧 360px 队列面板容器：从右缘滑入 200ms，左侧 1px 描边分隔，无阴影。
class _QueuePanelSurface extends StatelessWidget {
  const _QueuePanelSurface({required this.onCleared});

  final VoidCallback onCleared;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<Offset>(
      tween: Tween(begin: const Offset(1, 0), end: Offset.zero),
      duration: AppTokens.durationBase,
      curve: AppTokens.curveEnter,
      builder: (context, offset, child) => SlideTransition(
        position: AlwaysStoppedAnimation(offset),
        child: child,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(left: BorderSide(color: colorScheme.outlineVariant)),
        ),
        child: QueuePanelBody(onCleared: onCleared),
      ),
    );
  }
}

/// 桌面播放栏：接入真实播放状态与控制器。
class _PlayerBarHost extends ConsumerWidget {
  const _PlayerBarHost({
    required this.onOpenFullscreen,
    required this.onOpenQueue,
  });

  final VoidCallback onOpenFullscreen;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    final streamsAsync = item == null || item.isLocal
        ? null
        : ref.watch(
            playbackStreamsProvider((
              bvid: item.bvid,
              aid: item.aid,
              cid: item.cid,
            )),
          );
    final streams = streamsAsync?.value ?? const <AudioStream>[];

    return PlayerBar(
      title: item?.title,
      subtitle: item?.author,
      coverUrl: item?.coverUrl,
      playing: state.isPlaying,
      loading: state.isBuffering,
      position: state.position,
      duration: state.duration,
      buffered: state.buffered,
      volume: state.volume,
      muted: state.volume <= 0,
      speed: state.speed,
      shuffle: state.shuffle,
      repeat: binding.repeatMode,
      qualityLabel: item == null || item.isLocal ? null : item.qualityLabel,
      qualityStreams: streams,
      selectedStreamId: item?.preferredStreamId,
      selectedSource: item?.preferredSource,
      queueCount: state.queue.length,
      onTogglePlay: binding.onTogglePlay,
      onPrevious: binding.onPrevious,
      onNext: binding.onNext,
      onSeek: binding.hasTrack ? binding.seek : null,
      onVolumeChanged: binding.hasTrack ? binding.setVolume : null,
      onToggleMute: binding.hasTrack ? binding.toggleMute : null,
      onSpeedChanged: binding.hasTrack ? binding.setSpeed : null,
      onPlaybackModeChanged: binding.onPlaybackModeChanged,
      onStreamSelected: binding.hasTrack && !binding.hasError
          ? binding.setPreferredStream
          : null,
      onOpenQueue: binding.hasTrack ? onOpenQueue : null,
      onOpenFullscreen: binding.hasTrack ? onOpenFullscreen : null,
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.navigationShell,
    required this.onCloseOverlay,
  });

  final StatefulNavigationShell navigationShell;
  final VoidCallback onCloseOverlay;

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
                        onTap: () {
                          onCloseOverlay();
                          navigationShell.goBranch(
                            destination.index,
                            initialLocation:
                                navigationShell.currentIndex ==
                                destination.index,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            _AccountFooter(
              onOpenAccount: () {
                onCloseOverlay();
                navigationShell.goBranch(
                  AppDestination.settings.index,
                  initialLocation:
                      navigationShell.currentIndex ==
                      AppDestination.settings.index,
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space5,
                AppTokens.space1,
                AppTokens.space5,
                AppTokens.space4,
              ),
              child: Text(
                'v${AppConstants.appVersion}',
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

/// 移动外壳：内容区 + （有曲目时）紧凑播放条 + 底部导航。
///
/// 全屏播放页通过根路由 push 打开，队列使用底部 Sheet。
class _MobileShell extends ConsumerWidget {
  const _MobileShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _openNowPlaying(BuildContext context, WidgetRef ref) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (context) => NowPlayingView(
          compact: true,
          onClose: () => Navigator.of(context).pop(),
          onOpenQueue: () => openQueueSheet(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final primary = AppDestination.primaryDestinations;
    final selectedIndex = primary.indexWhere(
      (destination) => destination.index == navigationShell.currentIndex,
    );

    // 监听播放状态：进入错误态 / 队列播放完毕时提示。
    ref.listen(playerStateProvider, (previous, next) {
      final prev = previous?.value;
      final state = next.value;
      if (state == null) return;
      final messenger = ScaffoldMessenger.of(context);
      if (state.hasError && !(prev?.hasError ?? false)) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(state.errorMessage ?? '无法播放，请稍后重试')),
          );
      } else if (state.status == PlayerStatus.completed &&
          prev?.status != PlayerStatus.completed) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('队列已播放完毕')));
      }
    });

    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;

    return Scaffold(
      body: Column(
        children: [
          Expanded(child: navigationShell),
          // 有曲目时在底部导航上方显示紧凑播放条；无曲目时不占空间。
          if (item != null)
            PlayerBar(
              compact: true,
              coverHeroTag: 'player-cover',
              title: item.title,
              coverUrl: item.coverUrl,
              playing: state.isPlaying,
              loading: state.isBuffering,
              position: state.position,
              duration: state.duration,
              onTogglePlay: binding.onTogglePlay,
              onNext: binding.onNext,
              onOpenFullscreen: () => _openNowPlaying(context, ref),
            ),
        ],
      ),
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
