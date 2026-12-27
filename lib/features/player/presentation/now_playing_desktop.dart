import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../domain/playback_item.dart';
import '../domain/player_state.dart';
import 'player_binding.dart';
import 'queue_panel.dart';
import 'widgets/player_bar.dart' show formatClock;
import 'widgets/player_controls.dart';
import 'widgets/player_cover.dart';
import 'widgets/player_progress.dart';
import 'widgets/video_comments_panel.dart';

/// 桌面端全屏播放详情页。
///
/// 与移动端上下长滚动布局不同，桌面端采用多栏工作台布局：
/// - 左栏：封面、标题 / UP 主、进度条与完整播放控制（固定宽度，垂直居中，矮窗口可滚动）；
/// - 中栏（当前曲目为多 P 且宽度充足时）：分 P 列表，支持按标题 / P 号过滤，点击直接切分 P；
/// - 右栏：独立滚动的评论区卡片（`VideoCommentsPanel` 非嵌入模式自带滚动与回到顶部）。
///
class DesktopNowPlayingView extends ConsumerStatefulWidget {
  const DesktopNowPlayingView({
    super.key,
    required this.onClose,
    required this.onOpenQueue,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenQueue;

  @override
  ConsumerState<DesktopNowPlayingView> createState() =>
      _DesktopNowPlayingViewState();
}

class _DesktopNowPlayingViewState extends ConsumerState<DesktopNowPlayingView> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _pageFilterController = TextEditingController();
  String _pageFilter = '';
  String? _lastBvidForPages;

  @override
  void dispose() {
    _pageFilterController.dispose();
    super.dispose();
  }

  void _resetPageFilterIfNeeded(PlaybackItem? item) {
    final bvid = item?.groupKey;
    if (bvid == _lastBvidForPages) return;
    _lastBvidForPages = bvid;
    if (_pageFilterController.text.isNotEmpty) {
      _pageFilterController.clear();
      _pageFilter = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    _resetPageFilterIfNeeded(item);

    final pages = _collectPages(state.queue, item);
    final pageStart = pages.isEmpty ? 0 : state.queue.indexOf(pages.first);
    final hasMultiPage = pages.length > 1;

    void openDrawer() => _scaffoldKey.currentState?.openEndDrawer();

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: Drawer(
        width: AppTokens.queuePanelWidth,
        child: SafeArea(
          child: QueuePanelBody(
            onCleared: () => _scaffoldKey.currentState?.closeEndDrawer(),
          ),
        ),
      ),
      body: Column(
        children: [
          _buildTopBar(context, state.queue.length, openDrawer),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final playerColumn = _DesktopPlayerColumn(
                  item: item,
                  state: state,
                  binding: binding,
                );

                // 宽屏多 P：左播放器 + 中分 P 列表 + 右评论三栏并排。
                if (hasMultiPage && width >= 1120) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 360, child: playerColumn),
                      _verticalDivider(context),
                      SizedBox(width: 300, child: _buildPageList(pageStart)),
                      _verticalDivider(context),
                      Expanded(child: _CommentsColumn(aid: item?.aid ?? 0)),
                    ],
                  );
                }

                // 中等桌面宽度或单 P：左播放器 + 右侧分 P/评论（或纯评论）。
                final playerWidth = width < 1000 ? 320.0 : 360.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: playerWidth, child: playerColumn),
                    _verticalDivider(context),
                    Expanded(
                      child: hasMultiPage
                          ? _DesktopSideTabs(
                              aid: item?.aid ?? 0,
                              pagesBuilder: (_) => _buildPageList(pageStart),
                            )
                          : _CommentsColumn(aid: item?.aid ?? 0),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageList(int pageStart) {
    final state = watchPlayerBinding(ref).state;
    final item = state.currentItem;
    final pages = _collectPages(state.queue, item);
    return _DesktopPageListPanel(
      pages: pages,
      startIndex: pageStart,
      currentIndex: state.currentIndex,
      onPlayAt: watchPlayerBinding(ref).playAt,
      filterController: _pageFilterController,
      filter: _pageFilter,
      onFilterChanged: (v) => setState(() => _pageFilter = v),
    );
  }

  Widget _verticalDivider(BuildContext context) {
    return VerticalDivider(
      width: 1,
      color: Theme.of(context).colorScheme.outlineVariant
          .withValues(alpha: 0.5),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    int queueCount,
    VoidCallback onOpenDrawer,
  ) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
        child: Row(
          children: [
            IconButton(
              tooltip: '返回',
              onPressed: widget.onClose,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: AppTokens.space2),
            Text('播放详情', style: theme.textTheme.titleMedium),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: onOpenDrawer,
              icon: const Icon(Icons.queue_music_rounded, size: 18),
              label: Text('队列 ($queueCount)'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopPlayerColumn extends StatelessWidget {
  const _DesktopPlayerColumn({
    required this.item,
    required this.state,
    required this.binding,
  });

  final PlaybackItem? item;
  final PlayerState state;
  final PlayerBinding binding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasError = binding.hasError;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTokens.space6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                    boxShadow: theme.brightness == Brightness.light
                        ? AppTokens.shadowHigh
                        : null,
                  ),
                  child: PlayerCover(
                    size: 280,
                    url: item?.coverUrl,
                    imagePath: item?.coverPath,
                    borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                    iconSize: 56,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.space6),
          Text(
            item?.title ?? '未在播放',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: hasError ? colorScheme.error : null,
              height: 1.35,
            ),
          ),
          const SizedBox(height: AppTokens.space2),
          Text(
            item?.author ?? '从搜索或视频详情中选择音频开始播放',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (item != null && item!.isLocal) ...[
            const SizedBox(height: AppTokens.space2),
            Text(
              '本地文件',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (hasError) ...[
            const SizedBox(height: AppTokens.space4),
            Container(
              padding: const EdgeInsets.all(AppTokens.space3),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              ),
              child: Column(
                children: [
                  Text(
                    state.errorMessage ?? '无法播放，请稍后重试',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space2),
                  FilledButton.tonal(
                    onPressed: binding.onRetry,
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space5),
          PlayerProgress(
            position: state.position,
            duration: state.duration,
            buffered: state.buffered,
            onSeek: binding.hasTrack ? binding.seek : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
            child: Row(
              children: [
                Text(
                  formatClock(state.position),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                Text(
                  formatClock(state.duration),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PlayerIconButton(
                tooltip: '上一首',
                icon: Icons.skip_previous_rounded,
                iconSize: 28,
                onPressed: binding.onPrevious,
              ),
              const SizedBox(width: AppTokens.space4),
              PlayerPlayButton(
                playing: state.isPlaying,
                loading: state.isBuffering,
                size: AppTokens.playerPlaySizeLg,
                onPressed: binding.onTogglePlay,
              ),
              const SizedBox(width: AppTokens.space4),
              PlayerIconButton(
                tooltip: '下一首',
                icon: Icons.skip_next_rounded,
                iconSize: 28,
                onPressed: binding.onNext,
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space4),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppTokens.space2,
            children: [
              PlayerPlaybackModeSelector(
                shuffle: state.shuffle,
                repeat: binding.repeatMode,
                onChanged: binding.onPlaybackModeChanged,
              ),
              PlayerVolumeControl(
                volume: state.volume,
                muted: state.volume <= 0,
                onChanged: binding.hasTrack ? binding.setVolume : null,
                onToggleMute: binding.hasTrack ? binding.toggleMute : null,
                width: AppTokens.playerVolumeWidth,
              ),
              PlayerSpeedButton(
                speed: state.speed,
                onChanged: binding.hasTrack ? binding.setSpeed : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DesktopPageListPanel extends StatelessWidget {
  const _DesktopPageListPanel({
    required this.pages,
    required this.startIndex,
    required this.currentIndex,
    required this.onPlayAt,
    required this.filterController,
    required this.filter,
    required this.onFilterChanged,
  });

  final List<PlaybackItem> pages;
  final int startIndex;
  final int currentIndex;
  final void Function(int index) onPlayAt;
  final TextEditingController filterController;
  final String filter;
  final ValueChanged<String> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final query = filter.trim().toLowerCase();
    final entries = <(int, PlaybackItem)>[];
    for (var i = 0; i < pages.length; i++) {
      final p = pages[i];
      if (query.isEmpty ||
          _pageLabel(p).toLowerCase().contains(query) ||
          'p${p.pageNo ?? i + 1}'.contains(query)) {
        entries.add((startIndex + i, p));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space2,
          ),
          child: Row(
            children: [
              Text('分 P 列表', style: theme.textTheme.titleSmall),
              const SizedBox(width: AppTokens.space2),
              Text(
                '共 ${pages.length} 个',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          child: SizedBox(
            height: 38,
            child: TextField(
              controller: filterController,
              onChanged: onFilterChanged,
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                isDense: true,
                hintText: '搜索分 P 标题或序号…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                  vertical: AppTokens.space2,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                suffixIcon: query.isNotEmpty
                    ? IconButton(
                        tooltip: '清除',
                        onPressed: () {
                          filterController.clear();
                          onFilterChanged('');
                        },
                        iconSize: 16,
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space2),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text(
                    '没有匹配的分 P',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final (realIndex, pageItem) = entries[i];
                    final current = realIndex == currentIndex;
                    return Material(
                      color: current
                          ? colorScheme.primaryContainer.withValues(alpha: 0.5)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () => onPlayAt(realIndex),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppTokens.space3,
                            vertical: AppTokens.space3,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  'P${pageItem.pageNo ?? i + 1}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: current
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                    fontWeight: current
                                        ? FontWeight.w700
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  pageItem.pageTitle?.isNotEmpty == true
                                      ? pageItem.pageTitle!
                                      : '分 P ${pageItem.pageNo ?? i + 1}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: current ? colorScheme.primary : null,
                                    fontWeight: current
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                              if (current)
                                Icon(
                                  Icons.play_arrow_rounded,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DesktopSideTabs extends StatelessWidget {
  const _DesktopSideTabs({required this.aid, required this.pagesBuilder});

  final int aid;
  final Widget Function(BuildContext context) pagesBuilder;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TabBar(
            tabs: [
              Tab(text: '分 P 列表'),
              Tab(text: '评论'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                Builder(builder: pagesBuilder),
                _CommentsColumn(aid: aid),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentsColumn extends StatelessWidget {
  const _CommentsColumn({required this.aid});

  final int aid;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.space4),
      child: VideoCommentsPanel(aid: aid),
    );
  }
}

String _pageLabel(PlaybackItem item) {
  final pageNo = item.pageNo ?? 0;
  final pageTitle = item.pageTitle;
  if (pageTitle == null || pageTitle.isEmpty) return 'P$pageNo';
  return 'P$pageNo · $pageTitle';
}

/// 从队列中筛选当前曲目所属视频的全部分 P（连续的 groupKey 段）。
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
    if (key == groupKey && i <= queue.indexOf(item)) {
      return queue.sublist(i, end);
    }
    i = end;
  }
  return [item];
}
