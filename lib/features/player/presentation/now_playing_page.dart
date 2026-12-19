import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/layout/mini_player_controller.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/breakpoints.dart';
import '../../../data/models/audio_stream.dart';
import '../application/player_providers.dart';
import 'player_binding.dart';
import 'widgets/player_bar.dart' show formatClock;
import 'widgets/player_controls.dart';
import 'widgets/player_cover.dart';
import 'widgets/player_progress.dart';
import 'widgets/video_comments_panel.dart';

/// 全屏播放页内容（docs/design.md 8.2）。
///
/// 纯展示：桌面端由外壳以内容区覆盖层承载，移动端由 [openNowPlayingPage]
/// 以根路由 push 承载，两种方式复用本组件。
/// 「电台」取向：大面积留白 + 一枚清晰的封面 + 一条精确的进度条，不做模糊铺底。
class NowPlayingView extends ConsumerStatefulWidget {
  const NowPlayingView({
    super.key,
    required this.onClose,
    required this.onOpenQueue,
    this.compact,
  });

  /// 返回 / 收起。
  final VoidCallback onClose;

  /// 打开队列面板（由外壳决定是桌面侧栏还是移动 Sheet）。
  final VoidCallback onOpenQueue;

  /// 是否为紧凑（移动）布局；为 null 时按宽度自动判断。
  final bool? compact;

  @override
  ConsumerState<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends ConsumerState<NowPlayingView> {
  /// 控制内容自下而上错开淡入（封面 → 标题 → 进度 → 控制）。
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _revealed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final compact = widget.compact ?? AppBreakpoints.isCompact(width);

    // 播放错误时控制行仅保留上一首/下一首，便于跳过坏曲目。
    final showSecondaryControls = !binding.hasError;

    final streamsAsync = item == null || item.isLocal || !compact
        ? null
        : ref.watch(
            playbackStreamsProvider((
              bvid: item.bvid,
              aid: item.aid,
              cid: item.cid,
            )),
          );
    final availableStreams = streamsAsync?.value ?? const <AudioStream>[];

    final coverSize = compact
        ? (width - 2 * AppTokens.space8).clamp(0.0, 360.0)
        : AppTokens.coverXl;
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
        crossAxisAlignment: compact
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            item?.title ?? '未在播放',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: compact ? TextAlign.center : TextAlign.start,
            style: theme.textTheme.titleLarge?.copyWith(
              color: binding.hasError ? colorScheme.error : null,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            item?.author ?? '从搜索或视频详情中选择音频开始播放',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: compact ? TextAlign.center : TextAlign.start,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (item != null && compact) ...[
            const SizedBox(height: AppTokens.space2),
            item.isLocal
                ? Text(
                    item.qualityLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  )
                : PlayerQualitySelector(
                    label: item.qualityLabel,
                    streams: availableStreams,
                    selectedStreamId: item.preferredStreamId,
                    selectedSource: item.preferredSource,
                    onSelected: binding.hasError
                        ? null
                        : binding.setPreferredStream,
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

    // 桌面端：歌曲详情页右侧改为只读 B 站评论区，播放控制统一放在底部播放栏。
    final commentsBlock = _Reveal(
      index: 2,
      revealed: _revealed,
      child: VideoCommentsPanel(aid: item?.aid ?? 0),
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
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (showSecondaryControls) ...[
            PlayerShuffleButton(
              shuffle: state.shuffle,
              onPressed: binding.onToggleShuffle,
            ),
            const SizedBox(width: AppTokens.space2),
          ],
          PlayerIconButton(
            tooltip: '上一首',
            icon: Icons.skip_previous_rounded,
            iconSize: 24,
            onPressed: binding.onPrevious,
          ),
          const SizedBox(width: AppTokens.space3),
          PlayerPlayButton(
            playing: state.isPlaying,
            loading: state.isBuffering,
            size: compact ? 56 : AppTokens.playerPlaySizeLg,
            onPressed: binding.onTogglePlay,
          ),
          const SizedBox(width: AppTokens.space3),
          PlayerIconButton(
            tooltip: '下一首',
            icon: Icons.skip_next_rounded,
            iconSize: 24,
            onPressed: binding.onNext,
          ),
          if (showSecondaryControls) ...[
            const SizedBox(width: AppTokens.space2),
            PlayerRepeatButton(
              mode: binding.repeatMode,
              onPressed: binding.onCycleRepeat,
            ),
          ],
        ],
      ),
    );

    final secondaryControls = _Reveal(
      index: 3,
      revealed: _revealed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PlayerVolumeControl(
            volume: state.volume,
            muted: state.volume <= 0,
            onChanged: binding.hasTrack ? binding.setVolume : null,
            onToggleMute: binding.hasTrack ? binding.toggleMute : null,
            width: compact ? AppTokens.playerVolumeWidth : 160,
          ),
          const SizedBox(width: AppTokens.space2),
          PlayerSpeedButton(
            speed: state.speed,
            onChanged: binding.hasTrack ? binding.setSpeed : null,
          ),
          const SizedBox(width: AppTokens.space2),
          TextButton.icon(
            onPressed: widget.onOpenQueue,
            icon: const Icon(Icons.queue_music_rounded, size: 20),
            label: Text('队列 (${state.queue.length})'),
          ),
        ],
      ),
    );

    final pagePadding = compact
        ? AppTokens.pagePaddingCompact
        : AppTokens.pagePaddingWide;
    final body = compact
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: AppTokens.space6),
              cover,
              const SizedBox(height: AppTokens.space6),
              titleBlock,
              const SizedBox(height: AppTokens.space6),
              progressBlock,
              const SizedBox(height: AppTokens.space6),
              mainControls,
              const SizedBox(height: AppTokens.space6),
              secondaryControls,
              if (item != null) ...[
                const SizedBox(height: AppTokens.space6),
                SizedBox(height: 320, child: commentsBlock),
              ],
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.topCenter, child: cover),
              const SizedBox(width: AppTokens.space10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    titleBlock,
                    const SizedBox(height: AppTokens.space5),
                    Expanded(child: commentsBlock),
                  ],
                ),
              ),
            ],
          );

    return Scaffold(
      body: Stack(
        children: [
          // 顶栏：左侧「收起」，桌面端右侧进入 Mini Player。
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              bottom: false,
              child: IconButton(
                tooltip: compact ? '返回' : '收起',
                onPressed: widget.onClose,
                icon: Icon(
                  compact
                      ? Icons.arrow_back_rounded
                      : Icons.expand_more_rounded,
                ),
              ),
            ),
          ),
          if (!compact)
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: IconButton(
                  tooltip: '迷你播放器',
                  onPressed: () {
                    ref.read(miniPlayerEnabledProvider.notifier).toggle();
                    widget.onClose();
                  },
                  icon: const Icon(Icons.picture_in_picture_alt_rounded),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              pagePadding,
              pagePadding + AppTokens.controlHit,
              pagePadding,
              pagePadding,
            ),
            child: compact ? SingleChildScrollView(child: body) : body,
          ),
        ],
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
    if (widget.revealed && !_shown) {
      _timer?.cancel();
      _timer = Timer(Duration(milliseconds: 40 * widget.index), () {
        if (mounted) setState(() => _shown = true);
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
