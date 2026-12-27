import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/breakpoints.dart';
import '../domain/playback_item.dart';
import 'now_playing_desktop.dart';
import 'player_binding.dart';
import 'widgets/player_bar.dart' show formatClock;
import 'widgets/player_controls.dart';
import 'widgets/player_cover.dart';
import 'widgets/player_progress.dart';
import 'widgets/video_comments_panel.dart';

/// 全屏播放详情页（docs/design.md 8.2）。
///
/// 移动端与桌面端共用：由外壳以根路由 push 承载，队列面板通过底部 Sheet 打开。
/// 「电台」取向：大面积留白 + 一枚清晰的封面 + 一条精确的进度条，不做模糊铺底。
class NowPlayingView extends ConsumerStatefulWidget {
  const NowPlayingView({
    super.key,
    required this.onClose,
    required this.onOpenQueue,
  });

  /// 返回。
  final VoidCallback onClose;

  /// 打开队列面板（由外壳决定以底部 Sheet 承载）。
  final VoidCallback onOpenQueue;

  @override
  ConsumerState<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends ConsumerState<NowPlayingView> {
  /// 控制内容自下而上错开淡入（封面 → 标题 → 进度 → 控制）。
  bool _revealed = false;

  /// 页面滚动后给顶栏铺上实底，避免内容与返回按钮重叠后看不清。
  bool _scrolled = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _revealed = true);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final scrolled =
        position.hasContentDimensions && position.pixels > AppTokens.space2;
    if (scrolled != _scrolled && mounted) {
      setState(() => _scrolled = scrolled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;

    // 桌面宽屏使用多栏专用布局（封面控制 / 分 P 列表 / 独立评论栏）。
    if (!AppBreakpoints.isCompact(width)) {
      return DesktopNowPlayingView(
        onClose: widget.onClose,
        onOpenQueue: widget.onOpenQueue,
      );
    }

    // 播放错误时控制行仅保留上一首/下一首，便于跳过坏曲目。
    final showSecondaryControls = !binding.hasError;

    final coverSize = (width - 2 * AppTokens.space8).clamp(0.0, 360.0);
    // 唯一允许的「氛围」：封面下方一层极淡的投影，让封面浮起。
    final baseShadow = AppTokens.shadowHigh.first;
    final coverShadow = theme.brightness == Brightness.dark
        ? baseShadow.copyWith(color: baseShadow.color.withValues(alpha: 0.06))
        : baseShadow;

    final cover = _Reveal(
      index: 0,
      revealed: _revealed,
      child: Hero(
        tag: 'player-cover',
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            boxShadow: [coverShadow],
          ),
          child: PlayerCover(
            size: coverSize,
            url: item?.coverUrl,
            imagePath: item?.coverPath,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            iconSize: 64,
          ),
        ),
      ),
    );

    final titleBlock = _Reveal(
      index: 1,
      revealed: _revealed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            item?.title ?? '未在播放',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              color: binding.hasError ? colorScheme.error : null,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            item?.author ?? '从搜索或视频详情中选择音频开始播放',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (item != null && item.isLocal) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              '本地文件',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (binding.hasError) ...[
            const SizedBox(height: AppTokens.space4),
            _ErrorBlock(message: state.errorMessage, onRetry: binding.onRetry),
          ],
        ],
      ),
    );

    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final commentsBlock = _Reveal(
      index: 2,
      revealed: _revealed,
      child: DeferredVideoCommentsPanel(aid: item?.aid ?? 0, embedded: true),
    );

    // 分 P 区块：仅当当前曲目是多 P 视频的分 P，且队列中该视频有多个分 P
    // 时显示；从收藏夹单曲入队（段内只有一个分 P）不显示。
    final List<PlaybackItem> pages = _collectPages(state.queue, item);
    final Widget pageBlock = _Reveal(
      index: 2,
      revealed: _revealed,
      child: _PageListBlock(
        pages: pages,
        startIndex: pages.isEmpty ? 0 : state.queue.indexOf(pages.first),
        currentIndex: item == null ? -1 : state.currentIndex,
        onPlayAt: binding.playAt,
      ),
    );

    final progressBlock = _Reveal(
      index: 2,
      revealed: _revealed,
      child: Column(
        children: [
          PlayerProgress(
            position: state.position,
            duration: state.duration,
            buffered: state.buffered,
            onSeek: binding.hasTrack ? binding.seek : null,
            thumbAlwaysVisible: true,
          ),
          const SizedBox(height: AppTokens.space1),
          Row(
            children: [
              Text(formatClock(state.position), style: timeStyle),
              const Spacer(),
              Text(formatClock(state.duration), style: timeStyle),
            ],
          ),
        ],
      ),
    );

    final mainControls = _Reveal(
      index: 3,
      revealed: _revealed,
      child: Row(
        children: [
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showSecondaryControls) ...[
                  PlayerPlaybackModeSelector(
                    shuffle: state.shuffle,
                    repeat: binding.repeatMode,
                    onChanged: binding.onPlaybackModeChanged,
                  ),
                  const SizedBox(width: AppTokens.space2),
                ],
                PlayerIconButton(
                  tooltip: '上一首',
                  icon: Icons.skip_previous_rounded,
                  iconSize: 24,
                  onPressed: binding.onPrevious,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTokens.space3),
          PlayerPlayButton(
            playing: state.isPlaying,
            loading: state.isBuffering,
            size: 56,
            onPressed: binding.onTogglePlay,
          ),
          const SizedBox(width: AppTokens.space3),
          Expanded(
            child: Row(
              children: [
                PlayerIconButton(
                  tooltip: '下一首',
                  icon: Icons.skip_next_rounded,
                  iconSize: 24,
                  onPressed: binding.onNext,
                ),
                const SizedBox(width: AppTokens.space2),
                IconButton(
                  tooltip: '播放队列',
                  onPressed: widget.onOpenQueue,
                  icon: Badge(
                    isLabelVisible: state.queue.isNotEmpty,
                    label: Text('${state.queue.length}'),
                    child: const Icon(Icons.queue_music_rounded),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final secondaryControls = _Reveal(
      index: 3,
      revealed: _revealed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PlayerVolumeControl(
            volume: state.volume,
            muted: state.volume <= 0,
            onChanged: binding.hasTrack ? binding.setVolume : null,
            onToggleMute: binding.hasTrack ? binding.toggleMute : null,
            width: AppTokens.playerVolumeWidth,
          ),
          const SizedBox(width: AppTokens.space2),
          PlayerSpeedButton(
            speed: state.speed,
            onChanged: binding.hasTrack ? binding.setSpeed : null,
          ),
        ],
      ),
    );

    final pagePadding = AppTokens.pagePaddingCompact;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: AppTokens.space6),
        cover,
        const SizedBox(height: AppTokens.space6),
        titleBlock,
        if (pages.length > 1) ...[
          const SizedBox(height: AppTokens.space4),
          pageBlock,
        ],
        const SizedBox(height: AppTokens.space6),
        progressBlock,
        const SizedBox(height: AppTokens.space6),
        mainControls,
        const SizedBox(height: AppTokens.space6),
        secondaryControls,
        if (item != null) ...[
          const SizedBox(height: AppTokens.space6),
          SizedBox(width: double.infinity, child: commentsBlock),
        ],
      ],
    );

    final topBarColor = theme.scaffoldBackgroundColor;
    final dividerColor = colorScheme.outlineVariant.withValues(alpha: 0.6);

    return Scaffold(
      body: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              pagePadding,
              pagePadding + AppTokens.controlHit,
              pagePadding,
              pagePadding,
            ),
            child: SingleChildScrollView(
              controller: _scrollController,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: body,
                ),
              ),
            ),
          ),
          // 顶栏：左侧「返回」；滚动后铺实底并置于内容之上，保证始终可辨。
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedContainer(
              duration: AppTokens.durationBase,
              curve: AppTokens.curveEnter,
              decoration: BoxDecoration(
                color: _scrolled
                    ? topBarColor
                    : topBarColor.withValues(alpha: 0),
                border: Border(
                  bottom: BorderSide(
                    color: _scrolled ? dividerColor : Colors.transparent,
                  ),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  height: AppTokens.controlHit,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: '返回',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 从队列中筛选当前曲目所属视频的全部分 P（连续的 groupKey 段）。
///
/// item 为 null 或不是多 P 分 P 时返回空列表；该视频在队列中只有一个分 P
/// （例如从收藏夹单曲入队）时返回长度 1 的列表，调用方据此不渲染区块。
List<PlaybackItem> _collectPages(List<PlaybackItem> queue, PlaybackItem? item) {
  final groupKey = item?.groupKey;
  if (item == null || groupKey == null) return const [];
  for (var i = 0; i < queue.length;) {
    final key = queue[i].groupKey;
    var end = i + 1;
    if (key != null) {
      while (end < queue.length && queue[end].groupKey == key) {
        end++;
      }
    }
    if (key == groupKey && i <= (queue.indexOf(item))) {
      return queue.sublist(i, end);
    }
    i = end;
  }
  // 队列中未找到（理论上不该发生）：只返回当前曲目本身。
  return [item];
}

/// 分 P 行文案：`P2 · 标题`，标题为空则只显示 P 序号。
String _pageRowLabel(PlaybackItem item) {
  final pageNo = item.pageNo ?? 0;
  final pageTitle = item.pageTitle;
  if (pageTitle == null || pageTitle.isEmpty) return 'P$pageNo';
  return 'P$pageNo · $pageTitle';
}

/// 播放页的分 P 区块：默认折叠，展开后竖向列出所有分 P。
class _PageListBlock extends StatefulWidget {
  const _PageListBlock({
    required this.pages,
    required this.startIndex,
    required this.currentIndex,
    required this.onPlayAt,
  });

  /// 该视频在队列中的全部分 P（顺序即队列顺序）。
  final List<PlaybackItem> pages;

  /// 当前播放曲目在真实队列中的索引。
  final int currentIndex;

  /// 按真实队列索引切换分 P。
  final void Function(int index) onPlayAt;

  /// 段首在真实队列中的索引。
  final int startIndex;

  @override
  State<_PageListBlock> createState() => _PageListBlockState();
}

class _PageListBlockState extends State<_PageListBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pages = widget.pages;
    final first = pages.first;
    final currentOffset = widget.currentIndex - widget.startIndex;
    final currentPage = currentOffset >= 0 && currentOffset < pages.length
        ? pages[currentOffset]
        : first;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.fromBorderSide(
          BorderSide(color: colorScheme.outlineVariant),
        ),
        color: colorScheme.surfaceContainerLow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 头部：点击展开 / 收起分 P 列表；具体分 P 行点击后播放。
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space3,
                  vertical: AppTokens.space2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _pageRowLabel(currentPage),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    Text(
                      '${pages.length} 个分 P',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppTokens.space1),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: AppTokens.durationFast,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 展开态：列出所有分 P，当前播放分 P 高亮；点击切换分 P。
          if (_expanded)
            for (var i = 0; i < pages.length; i++)
              _PageRow(
                label: _pageRowLabel(pages[i]),
                current: widget.currentIndex == widget.startIndex + i,
                onPlay: () => widget.onPlayAt(widget.startIndex + i),
              ),
        ],
      ),
    );
  }
}

/// 展开后的单个分 P 行。
class _PageRow extends StatelessWidget {
  const _PageRow({
    required this.label,
    required this.current,
    required this.onPlay,
  });

  final String label;
  final bool current;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              // 当前分 P 左侧 accent 竖条。
              Container(
                width: 3,
                height: 18,
                margin: const EdgeInsets.only(right: AppTokens.space2),
                decoration: BoxDecoration(
                  color: current ? colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
              ),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: current ? colorScheme.primary : null,
                  ),
                ),
              ),
              if (current)
                Icon(
                  Icons.play_arrow_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 错误态：可读文案 + 「重试」。
class _ErrorBlock extends StatelessWidget {
  const _ErrorBlock({required this.message, this.onRetry});

  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.error_outline, color: colorScheme.error),
        const SizedBox(width: AppTokens.space3),
        Expanded(
          child: Text(
            message ?? '无法播放，请稍后重试',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.error,
            ),
          ),
        ),
        FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
      ],
    );
  }
}

/// 进入动效：自下而上 16px 位移淡入，四段错开 40ms。
///
/// 每个分段各自等待 `40ms × index` 后开始过渡，避免依赖外部动画控制器。
class _Reveal extends StatefulWidget {
  const _Reveal({
    required this.index,
    required this.revealed,
    required this.child,
  });

  final int index;
  final bool revealed;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  bool _shown = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Reveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    // 已显示或计时器已在等待时不再重建 Timer，避免播放进度刷新触发
    // didUpdateWidget 把延迟动画无限推迟（控件一直 Opacity(0) 但占位还在）。
    if (widget.revealed && !_shown && _timer == null) {
      _timer = Timer(Duration(milliseconds: 40 * widget.index), () {
        _timer = null;
        if (mounted && !_shown) setState(() => _shown = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 自下而上 16px 位移 + 淡入。
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _shown ? 1 : 0),
      duration: _shown ? AppTokens.durationSlow : Duration.zero,
      curve: AppTokens.curveEnter,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - t)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}
