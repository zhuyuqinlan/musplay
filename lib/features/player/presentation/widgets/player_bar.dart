import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../data/models/audio_stream.dart';
import 'player_controls.dart';
import 'player_cover.dart';
import 'player_progress.dart';

/// 播放栏：桌面端位于内容区底部（78px），移动端为底部导航上方的紧凑条（64px）。
///
/// 纯展示组件：不依赖任何播放控制器，所有状态由外部通过构造参数传入，
/// 回调为 null 即表示该能力不可用（按钮禁用）。
/// `const PlayerBar()` 仍然合法，表示「未在播放」的空闲态。
///
/// 布局分三档（见 docs/design.md 8.1）：
/// - ≥ [AppTokens.playerBarWide]：封面 · 标题 | 进度+时间 | 控制 · 音量 · 倍速 · 队列
/// - ≥ [AppTokens.playerBarMedium]：隐藏音量滑杆，其余保留
/// - 更窄：进度条收为播放栏顶部 2px 细线，仅保留封面/标题与主控制
///
/// [compact] 为 true 时用于移动端紧凑播放条：只保留 封面/标题 · 播放 · 下一首，
/// 进度为顶部 2px 细线。紧凑模式仅在有曲目时由外部决定是否渲染。
class PlayerBar extends StatelessWidget {
  const PlayerBar({
    super.key,
    this.title,
    this.subtitle,
    this.coverUrl,
    this.coverPath,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.volume = 1,
    this.muted = false,
    this.speed = 1,
    this.shuffle = false,
    this.repeat = PlayerRepeatMode.off,
    this.queueCount,
    this.qualityLabel,
    this.qualityStreams = const [],
    this.selectedStreamId,
    this.selectedSource,
    this.onTogglePlay,
    this.onPrevious,
    this.onNext,
    this.onSeek,
    this.onVolumeChanged,
    this.onToggleMute,
    this.onSpeedChanged,
    this.onPlaybackModeChanged,
    this.onStreamSelected,
    this.onOpenQueue,
    this.onOpenFullscreen,
    this.compact = false,
    this.coverHeroTag,
  });

  final String? title;
  final String? subtitle;
  final String? coverUrl;
  final String? coverPath;

  final bool playing;
  final bool loading;

  final Duration position;
  final Duration duration;
  final Duration buffered;

  final double volume;
  final bool muted;
  final double speed;
  final bool shuffle;
  final PlayerRepeatMode repeat;

  /// 队列曲目数；为 null 时不显示角标。
  final int? queueCount;

  /// 当前音质标签与可选音频流（桌面播放栏音质下拉框）。
  final String? qualityLabel;
  final List<AudioStream> qualityStreams;
  final int? selectedStreamId;
  final AudioSource? selectedSource;

  final VoidCallback? onTogglePlay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<double>? onVolumeChanged;
  final VoidCallback? onToggleMute;
  final ValueChanged<double>? onSpeedChanged;
  final ValueChanged<PlayerPlaybackMode>? onPlaybackModeChanged;
  final ValueChanged<AudioStream>? onStreamSelected;
  final VoidCallback? onOpenQueue;

  /// 点击封面/标题打开全屏播放页。
  final VoidCallback? onOpenFullscreen;

  /// 移动端紧凑布局。
  final bool compact;

  /// 封面 Hero 标识；为 null 时不参与 Hero 过渡。
  final String? coverHeroTag;

  bool get _hasTrack => title != null;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;

    return Container(
      decoration: BoxDecoration(
        color: appColors.playerBar,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final showInlineProgress =
              !compact && width >= AppTokens.playerBarMedium;
          final showVolume = width >= AppTokens.playerBarWide;
          final showQuality =
              !compact &&
              width >= AppTokens.playerBarMedium &&
              (qualityLabel?.isNotEmpty ?? false);
          final barHeight = compact
              ? AppTokens.playerBarHeightCompact
              : AppTokens.playerBarHeight;
          final horizontalPadding = compact
              ? AppTokens.space3
              : AppTokens.space5;

          return Column(
            children: [
              // 窄栏：进度收为顶部 2px 细线
              if (!showInlineProgress)
                _ThinProgress(
                  position: position,
                  duration: duration,
                  visible: _hasTrack,
                ),
              SizedBox(
                height:
                    barHeight -
                    (showInlineProgress ? 0 : AppTokens.playerProgressThin),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  child: Row(
                    children: [
                      _TrackInfo(
                        title: title ?? '未在播放',
                        subtitle: compact
                            ? null
                            : subtitle ?? '从搜索或视频详情中选择音频开始播放',
                        coverUrl: coverUrl,
                        coverPath: coverPath,
                        enabled: _hasTrack,
                        onTap: _hasTrack ? onOpenFullscreen : null,
                        compact: compact,
                        heroTag: coverHeroTag,
                      ),
                      if (showInlineProgress) ...[
                        const SizedBox(width: AppTokens.space6),
                        Expanded(
                          child: _InlineProgress(
                            position: position,
                            duration: duration,
                            buffered: buffered,
                            onSeek: _hasTrack ? onSeek : null,
                            showTime: width >= AppTokens.playerBarWide,
                          ),
                        ),
                        const SizedBox(width: AppTokens.space6),
                      ] else
                        const Spacer(),
                      if (!compact) ...[
                        PlayerPlaybackModeSelector(
                          shuffle: shuffle,
                          repeat: repeat,
                          onChanged: _hasTrack
                              ? onPlaybackModeChanged
                              : null,
                        ),
                        const SizedBox(width: AppTokens.space2),
                        PlayerIconButton(
                          tooltip: '上一首',
                          icon: Icons.skip_previous_rounded,
                          iconSize: 24,
                          onPressed: _hasTrack ? onPrevious : null,
                        ),
                        const SizedBox(width: AppTokens.space1),
                      ],
                      PlayerPlayButton(
                        playing: playing,
                        loading: loading,
                        size: compact
                            ? AppTokens.controlHit
                            : AppTokens.playerPlaySize,
                        onPressed: _hasTrack ? onTogglePlay : null,
                      ),
                      const SizedBox(width: AppTokens.space1),
                      PlayerIconButton(
                        tooltip: '下一首',
                        icon: Icons.skip_next_rounded,
                        iconSize: 24,
                        onPressed: _hasTrack ? onNext : null,
                      ),
                      if (!compact) ...[
                        if (showQuality) ...[
                          const SizedBox(width: AppTokens.space2),
                          PlayerQualitySelector(
                            label: qualityLabel!,
                            streams: qualityStreams,
                            selectedStreamId: selectedStreamId,
                            selectedSource: selectedSource,
                            onSelected: _hasTrack ? onStreamSelected : null,
                          ),
                        ],
                        const SizedBox(width: AppTokens.space1),
                        if (showVolume)
                          PlayerVolumeControl(
                            volume: volume,
                            muted: muted,
                            onChanged: onVolumeChanged,
                            onToggleMute: onToggleMute,
                            width: AppTokens.playerBarVolumeWidth,
                          ),
                        if (showVolume) const SizedBox(width: AppTokens.space2),
                        if (width >= AppTokens.playerBarMedium)
                          PlayerSpeedButton(
                            speed: speed,
                            onChanged: _hasTrack ? onSpeedChanged : null,
                          ),
                        const SizedBox(width: AppTokens.space1),
                        _QueueButton(count: queueCount, onPressed: onOpenQueue),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 左侧曲目信息：封面 + 标题/副标题，整体可点击打开全屏播放页。
class _TrackInfo extends StatelessWidget {
  const _TrackInfo({
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    this.coverPath,
    required this.enabled,
    this.onTap,
    this.compact = false,
    this.heroTag,
  });

  final String title;
  final String? subtitle;
  final String? coverUrl;
  final String? coverPath;
  final bool enabled;
  final VoidCallback? onTap;
  final bool compact;

  /// 封面 Hero 标识；为 null 时不参与 Hero 过渡。
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space1,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              HeroMode(
                enabled: heroTag != null,
                child: Hero(
                  tag: heroTag ?? 'player-bar-cover',
                  child: PlayerCover(
                    size: compact ? 40 : AppTokens.coverSm,
                    url: coverUrl,
                    imagePath: coverPath,
                    borderRadius: compact
                        ? BorderRadius.circular(AppTokens.radiusSm)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 160 : 220),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: enabled ? null : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放栏内嵌进度：进度条 + 左侧已播时间、右侧总时长（宽栏）。
class _InlineProgress extends StatelessWidget {
  const _InlineProgress({
    required this.position,
    required this.duration,
    required this.buffered,
    required this.onSeek,
    required this.showTime,
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;
  final ValueChanged<Duration>? onSeek;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        if (showTime) ...[
          Text(formatClock(position), style: style),
          const SizedBox(width: AppTokens.space3),
        ],
        Expanded(
          child: PlayerProgress(
            position: position,
            duration: duration,
            buffered: buffered,
            onSeek: onSeek,
          ),
        ),
        if (showTime) ...[
          const SizedBox(width: AppTokens.space3),
          Text(formatClock(duration), style: style),
        ],
      ],
    );
  }
}

/// 窄栏顶部细进度：不可拖动，仅示意播放进度。
class _ThinProgress extends StatelessWidget {
  const _ThinProgress({
    required this.position,
    required this.duration,
    required this.visible,
  });

  final Duration position;
  final Duration duration;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final total = duration.inMilliseconds;
    final ratio = total <= 0
        ? 0.0
        : (position.inMilliseconds / total).clamp(0.0, 1.0);
    return SizedBox(
      height: AppTokens.playerProgressThin,
      child: visible
          ? LinearProgressIndicator(value: ratio)
          : Container(color: colorScheme.surfaceContainerHighest),
    );
  }
}

/// 队列按钮：有曲目时显示数量角标。
class _QueueButton extends StatelessWidget {
  const _QueueButton({required this.count, this.onPressed});

  final int? count;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    return IconButton(
      tooltip: '播放队列',
      onPressed: onPressed,
      iconSize: 20,
      color: colorScheme.onSurfaceVariant,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.queue_music_rounded),
          if (count != null && count! > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: appColors.accent,
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
                child: Text(
                  count! > 99 ? '99+' : '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: appColors.onAccent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 将时长格式化为 `m:ss` / `h:mm:ss`（进度条时间用）。
String formatClock(Duration duration) {
  final total = duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${two(minutes)}:$two(seconds)'
      : '$minutes:${two(seconds)}';
}
