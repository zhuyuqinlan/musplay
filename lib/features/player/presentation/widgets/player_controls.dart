import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../data/models/audio_stream.dart';

/// 循环模式。
enum PlayerRepeatMode { off, all, one }

/// 底部播放栏的三态播放顺序选择：随机 / 列表循环 / 单曲循环。
///
/// [sequential] 表示顺序播放（三项均未选中）。
enum PlayerPlaybackMode { sequential, shuffle, repeatAll, repeatOne }

/// 音质下拉选择器：显示当前音质，点击展开全部可用音质。
class PlayerQualitySelector extends StatelessWidget {
  const PlayerQualitySelector({
    super.key,
    required this.label,
    required this.streams,
    this.selectedStreamId,
    this.selectedSource,
    this.onSelected,
  });

  final String label;
  final List<AudioStream> streams;
  final int? selectedStreamId;
  final AudioSource? selectedSource;
  final ValueChanged<AudioStream>? onSelected;

  bool _isSelected(AudioStream stream) {
    return stream.id == selectedStreamId &&
        (selectedSource == null || stream.source == selectedSource);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;
    final enabled = onSelected != null && streams.isNotEmpty;

    final content = Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: enabled
                  ? colorScheme.onSurface
                  : colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            Icons.arrow_drop_down_rounded,
            size: 18,
            color: enabled
                ? colorScheme.onSurfaceVariant
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
        ],
      ),
    );

    if (!enabled) {
      return Tooltip(
        message: '选择音质',
        child: Semantics(button: true, enabled: false, child: content),
      );
    }

    return PopupMenuButton<AudioStream>(
      tooltip: '选择音质',
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      itemBuilder: (context) => [
        for (final stream in streams)
          PopupMenuItem<AudioStream>(
            value: stream,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: AppTokens.space5,
                  child: _isSelected(stream)
                      ? Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: appColors.accent,
                        )
                      : null,
                ),
                const SizedBox(width: AppTokens.space2),
                Text(
                  stream.qualityLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: _isSelected(stream)
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: _isSelected(stream) ? appColors.accent : null,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: content,
    );
  }
}

/// 主播放键：播放/暂停切换的图标使用 [AppTokens.curveEmphasized] 做缩放过渡，
/// 暂停时轻微缩小，营造「按下去」的节奏感。
class PlayerPlayButton extends StatelessWidget {
  const PlayerPlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.loading = false,
    this.size = AppTokens.playerPlaySize,
  });

  final bool playing;
  final VoidCallback? onPressed;

  /// 加载中：以 18px 环形进度替换图标，按钮尺寸不变。
  final bool loading;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final iconSize = size * 0.54;

    return SizedBox(
      width: size,
      height: size,
      child: IconButton.filled(
        onPressed: loading ? null : onPressed,
        tooltip: playing ? '暂停' : '播放',
        style: IconButton.styleFrom(
          minimumSize: Size(size, size),
          iconSize: iconSize,
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          disabledBackgroundColor: colorScheme.primary.withValues(alpha: 0.7),
          disabledForegroundColor: colorScheme.onPrimary,
          shape: const CircleBorder(),
        ),
        icon: AnimatedSwitcher(
          duration: AppTokens.durationSlow,
          switchInCurve: AppTokens.curveEmphasized,
          switchOutCurve: AppTokens.curveExit,
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: loading
              ? const SizedBox(
                  key: ValueKey('loading'),
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(playing),
                ),
        ),
      ),
    );
  }
}

/// 播放/暂停以外的控制按钮：统一 44 点击区、20px 图标、必带 tooltip。
class PlayerIconButton extends StatelessWidget {
  const PlayerIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.onPressed,
    this.selected = false,
    this.iconSize = 20,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  /// 激活态（随机/循环开启）：图标使用强调色。
  final bool selected;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      iconSize: iconSize,
      color: selected ? appColors.accent : colorScheme.onSurfaceVariant,
      icon: Icon(icon),
    );
  }
}

/// 循环模式按钮：根据 [mode] 切换图标与激活态。
class PlayerRepeatButton extends StatelessWidget {
  const PlayerRepeatButton({
    super.key,
    required this.mode,
    required this.onPressed,
  });

  final PlayerRepeatMode mode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (mode) {
      PlayerRepeatMode.off => (Icons.repeat_rounded, '循环：关'),
      PlayerRepeatMode.all => (Icons.repeat_rounded, '循环：列表'),
      PlayerRepeatMode.one => (Icons.repeat_one_rounded, '循环：单曲'),
    };
    return PlayerIconButton(
      tooltip: label,
      icon: icon,
      selected: mode != PlayerRepeatMode.off,
      onPressed: onPressed,
    );
  }
}

/// 随机播放按钮。
class PlayerShuffleButton extends StatelessWidget {
  const PlayerShuffleButton({
    super.key,
    required this.shuffle,
    required this.onPressed,
  });

  final bool shuffle;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PlayerIconButton(
      tooltip: '随机播放',
      icon: Icons.shuffle_rounded,
      selected: shuffle,
      onPressed: onPressed,
    );
  }
}

/// 三态播放顺序选择器：随机播放 / 列表循环 / 单曲循环放在同一组内。
///
/// 再次点击当前选中项会回到顺序播放（三项均不选中）。
class PlayerPlaybackModeSelector extends StatelessWidget {
  const PlayerPlaybackModeSelector({
    super.key,
    required this.shuffle,
    required this.repeat,
    this.onChanged,
  });

  final bool shuffle;
  final PlayerRepeatMode repeat;
  final ValueChanged<PlayerPlaybackMode>? onChanged;

  PlayerPlaybackMode get mode {
    if (shuffle) return PlayerPlaybackMode.shuffle;
    return switch (repeat) {
      PlayerRepeatMode.all => PlayerPlaybackMode.repeatAll,
      PlayerRepeatMode.one => PlayerPlaybackMode.repeatOne,
      PlayerRepeatMode.off => PlayerPlaybackMode.sequential,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    final current = mode;
    final enabled = onChanged != null;

    Widget segment(
      PlayerPlaybackMode value,
      IconData icon,
      String tooltip,
    ) {
      final selected = current == value;
      return Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? appColors.accentSoft() : Colors.transparent,
          child: InkWell(
            onTap: enabled
                ? () => onChanged!(
                    current == value ? PlayerPlaybackMode.sequential : value,
                  )
                : null,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Icon(
                icon,
                size: 18,
                color: selected
                    ? appColors.accent
                    : colorScheme.onSurfaceVariant.withValues(
                        alpha: enabled ? 1 : 0.45,
                      ),
              ),
            ),
          ),
        ),
      );
    }

    Widget divider() => Container(
      width: 1,
      height: 18,
      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
    );

    return Container(
      height: 36,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment(PlayerPlaybackMode.shuffle, Icons.shuffle_rounded, '随机播放'),
          divider(),
          segment(PlayerPlaybackMode.repeatAll, Icons.repeat_rounded, '列表循环'),
          divider(),
          segment(
            PlayerPlaybackMode.repeatOne,
            Icons.repeat_one_rounded,
            '单曲循环',
          ),
        ],
      ),
    );
  }
}

/// 倍速按钮：非 1.0x 时显示为强调色文字胶囊，点击打开菜单。
class PlayerSpeedButton extends StatelessWidget {
  const PlayerSpeedButton({
    super.key,
    required this.speed,
    required this.onChanged,
    this.onPressed,
  });

  final double speed;
  final ValueChanged<double>? onChanged;

  /// 覆盖默认的菜单行为；为 null 时使用内置 [PopupMenuButton]。
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    final active = speed != 1.0;
    final label = active ? '${_format(speed)}x' : '1x';

    // 按钮仅作为菜单触发器的视觉外观，真正的点击由 PopupMenuButton 接管。
    final button = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
      child: TextButton(
        onPressed: onPressed ?? () {},
        style: TextButton.styleFrom(
          minimumSize: const Size(AppTokens.controlHit, AppTokens.controlHit),
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: active ? appColors.accent : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    if (onPressed != null) return button;
    return PopupMenuButton<double>(
      tooltip: '倍速',
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final value in AppTokens.playbackSpeeds)
          PopupMenuItem(
            value: value,
            child: _SpeedMenuItem(value: value, selected: value == speed),
          ),
      ],
      child: IgnorePointer(child: button),
    );
  }
}

String _format(double value) {
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
}

class _SpeedMenuItem extends StatelessWidget {
  const _SpeedMenuItem({required this.value, required this.selected});

  final double value;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: AppTokens.space5,
          child: selected
              ? Icon(Icons.check_rounded, size: 18, color: appColors.accent)
              : null,
        ),
        Text(
          '${_format(value)}x',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? appColors.accent : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// 音量控件：图标点击静音切换，滑杆调节音量。
///
/// 静音或音量为 0 时显示 `volume_off`，低音量 `volume_mute`，其余 `volume_up`。
class PlayerVolumeControl extends StatelessWidget {
  const PlayerVolumeControl({
    super.key,
    required this.volume,
    required this.onChanged,
    this.muted = false,
    this.onToggleMute,
    this.width = AppTokens.playerVolumeWidth,
  });

  final double volume;
  final ValueChanged<double>? onChanged;

  final bool muted;
  final VoidCallback? onToggleMute;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final effective = muted ? 0.0 : volume;
    final icon = effective == 0
        ? Icons.volume_off_rounded
        : effective < 0.5
        ? Icons.volume_mute_rounded
        : Icons.volume_up_rounded;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: muted ? '取消静音' : '静音',
          onPressed: onToggleMute,
          icon: Icon(icon),
          color: colorScheme.onSurfaceVariant,
        ),
        SizedBox(
          width: width,
          child: IgnorePointer(
            ignoring: onChanged == null,
            child: Slider(
              value: effective.clamp(0.0, 1.0),
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ],
    );
  }
}
