import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../application/player_providers.dart';
import '../domain/playback_item.dart';
import 'player_binding.dart';

/// 打开队列面板：桌面端右侧 360px 固定面板，移动端底部 Sheet（约 70% 高度）。
///
/// 桌面端由调用方通过 Stack 承载 [QueuePanelBody]，这里只提供移动端 Sheet。
Future<void> openQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTokens.radiusXl),
      ),
    ),
    builder: (context) => SizedBox(
      height:
          MediaQuery.sizeOf(context).height * AppTokens.queueSheetHeightFactor,
      child: QueuePanelBody(onCleared: () => Navigator.of(context).pop()),
    ),
  );
}

/// 播放队列面板内容（docs/design.md 8.3）。
///
/// 桌面端面板与移动端 Sheet 复用本组件。
class QueuePanelBody extends ConsumerStatefulWidget {
  const QueuePanelBody({super.key, required this.onCleared});

  /// 清空队列后的回调（用于关闭面板）。
  final VoidCallback onCleared;

  @override
  ConsumerState<QueuePanelBody> createState() => _QueuePanelBodyState();
}

class _QueuePanelBodyState extends ConsumerState<QueuePanelBody> {
  /// 列表项的 GlobalKey，用于自动滚动到当前曲目。
  final _itemKeys = <String, GlobalKey>{};

  /// 上一次已知的当前曲目 ID；仅在其变化时自动滚动，避免播放进度更新
  /// 反复触发 ensureVisible 与用户滚动“打架”。
  String? _lastCurrentId;
  bool _ensureScheduled = false;

  @override
  void initState() {
    super.initState();
    _lastCurrentId = ref
        .read(playbackCoordinatorProvider)
        .state
        .currentItem
        ?.id;
    ref.listenManual(playerStateProvider, (previous, next) {
      final currentId = ref
          .read(playbackCoordinatorProvider)
          .state
          .currentItem
          ?.id;
      if (currentId == _lastCurrentId) return;
      _lastCurrentId = currentId;
      _scheduleEnsureCurrentVisible();
    });
    _scheduleEnsureCurrentVisible();
  }

  void _scheduleEnsureCurrentVisible() {
    if (_ensureScheduled) return;
    _ensureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureScheduled = false;
      _ensureCurrentVisible();
    });
  }

  void _ensureCurrentVisible() {
    if (!mounted) return;
    final state = ref.read(playbackCoordinatorProvider).state;
    final item = state.currentItem;
    final key = item == null ? null : _itemKeys[item.id];
    final target = key?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: AppTokens.durationBase,
        curve: AppTokens.curveEnter,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space5,
            AppTokens.space2,
            AppTokens.space3,
            AppTokens.space2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '播放队列 · ${state.queue.length} 首',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              TextButton(
                // 队列为空时禁用；只有一首时也允许清空。
                onPressed: state.queue.isEmpty
                    ? null
                    : () {
                        binding.clearQueue();
                        widget.onCleared();
                      },
                child: const Text('清空'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: state.queue.isEmpty
              ? const _EmptyQueue()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space3,
                    AppTokens.space2,
                    AppTokens.space3,
                    AppTokens.space8,
                  ),
                  itemCount: state.queue.length,
                  itemBuilder: (context, index) {
                    final item = state.queue[index];
                    return _QueueTile(
                      key: _itemKeys.putIfAbsent(item.id, GlobalKey.new),
                      item: item,
                      current: index == state.currentIndex,
                      playing: state.isPlaying,
                      onPlay: () => binding.playAt(index),
                      onRemove: () => binding.removeAt(index),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// 单个队列项：标题、UP 主、正在播放音柱、移除按钮。
class _QueueTile extends StatefulWidget {
  const _QueueTile({
    super.key,
    required this.item,
    required this.current,
    required this.playing,
    required this.onPlay,
    required this.onRemove,
  });

  final PlaybackItem item;
  final bool current;
  final bool playing;
  final VoidCallback onPlay;

  /// 移除该队列项；移除当前曲目时会自动切到下一首。
  final VoidCallback onRemove;

  @override
  State<_QueueTile> createState() => _QueueTileState();
}

class _QueueTileState extends State<_QueueTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;
    final item = widget.item;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPlay,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          hoverColor: appColors.hover,
          highlightColor: appColors.hover,
          onLongPress: () => setState(() => _hovered = true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            child: Row(
              children: [
                // 当前曲目左侧 3px accent 竖条。
                AnimatedContainer(
                  duration: AppTokens.durationBase,
                  curve: AppTokens.curveEnter,
                  width: 3,
                  height: 40,
                  decoration: BoxDecoration(
                    color: widget.current
                        ? appColors.accent
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                  ),
                ),
                const SizedBox(width: AppTokens.space3),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: widget.current ? colorScheme.primary : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.author.isEmpty ? '未知 UP 主' : item.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space2),
                // 正在播放标识：3 根跳动的音柱，仅播放中显示。
                SizedBox(
                  width: AppTokens.controlHit - 8,
                  child: widget.current && widget.playing
                      ? const _EqualizerBars()
                      : null,
                ),
                // 移除按钮默认隐藏，悬停时显示。
                AnimatedOpacity(
                  duration: AppTokens.durationFast,
                  opacity: _hovered || widget.current ? 1 : 0,
                  child: IconButton(
                    tooltip: '移除',
                    onPressed: widget.onRemove,
                    iconSize: 18,
                    color: colorScheme.onSurfaceVariant,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 正在播放标识：3 根音柱，高度 4–12px 往复，错开 120ms。
class _EqualizerBars extends StatefulWidget {
  const _EqualizerBars();

  @override
  State<_EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<_EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 减少动效时静态显示。
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (index) {
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            // 三根柱子错开 120ms（约 0.2 个周期）。
            final phase = (_controller.value + index * 0.2) % 1.0;
            final t = (phase * 2 - 1).abs(); // 0→1→0
            final height = 4 + 8 * (1 - t);
            return Container(
              width: 3,
              height: height,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(AppTokens.radiusFull),
              ),
            );
          },
        );
      }),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.queue_music_rounded,
              size: 48,
              color: colorScheme.outlineVariant,
            ),
            const SizedBox(height: AppTokens.space4),
            Text('队列是空的', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppTokens.space1),
            Text(
              '在列表或视频详情页点「加入队列」',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
