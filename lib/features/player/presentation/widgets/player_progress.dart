import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_tokens.dart';

/// 播放进度条：轨道分「已播放 / 已缓冲 / 未缓冲」三段。
///
/// - 轨道高 [AppTokens.playerProgressHeight]，圆角 [AppTokens.radiusFull]；
/// - 圆点（[AppTokens.playerProgressThumb]）仅在悬停、拖动或
///   [thumbAlwaysVisible] 时出现，尺寸变化 120ms；
/// - 可拖动区域高度固定为 [AppTokens.controlHit]，满足最小点击面积；
/// - 拖动过程中通过 [onDrag] 实时回报，松手后通过 [onSeek] 回报最终位置，
///   两者都为 null 时仅作展示。
class PlayerProgress extends StatefulWidget {
  const PlayerProgress({
    super.key,
    required this.position,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.onSeek,
    this.onDrag,
    this.thumbAlwaysVisible = false,
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<Duration>? onDrag;
  final bool thumbAlwaysVisible;

  @override
  State<PlayerProgress> createState() => _PlayerProgressState();
}

class _PlayerProgressState extends State<PlayerProgress> {
  bool _hovering = false;
  bool _dragging = false;
  double _dragRatio = 0;

  bool get _interactive => widget.onSeek != null;

  double get _ratio {
    if (_dragging) return _dragRatio;
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (widget.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  double get _bufferedRatio {
    final total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (widget.buffered.inMilliseconds / total).clamp(0.0, 1.0);
  }

  void _update(DragUpdateDetails details, double width) {
    setState(() {
      _dragRatio = (details.localPosition.dx / width).clamp(0.0, 1.0);
    });
    widget.onDrag?.call(_ratioToDuration());
  }

  Duration _ratioToDuration() {
    final total = widget.duration.inMilliseconds;
    return Duration(milliseconds: (total * _ratio).round());
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    final trackHeight = AppTokens.playerProgressHeight;
    final thumbSize = AppTokens.playerProgressThumb;
    final showThumb = widget.thumbAlwaysVisible || _hovering || _dragging;

    // 总时长未知时仅显示缓冲活动，不可拖动。
    // 注意：不可用无限动画（否则 pumpAndSettle 永不结束），这里用 0 进度静态轨道代替。
    if (widget.duration.inMilliseconds <= 0) {
      return SizedBox(
        height: AppTokens.playerProgressThin,
        child: ColoredBox(color: colorScheme.surfaceContainerHighest),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final ratio = _ratio;
        final bufferedWidth = _bufferedRatio * width;

        return MouseRegion(
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          cursor: _interactive ? SystemMouseCursors.click : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: _interactive
                ? (details) => setState(() {
                    _dragging = true;
                    _dragRatio = (details.localPosition.dx / width).clamp(
                      0.0,
                      1.0,
                    );
                  })
                : null,
            onHorizontalDragUpdate: _interactive
                ? (details) => _update(details, width)
                : null,
            onHorizontalDragEnd: _interactive
                ? (details) {
                    // 先基于当前拖动比例计算目标位置，再结束拖动状态，
                    // 否则 _ratio 会回退到旧的播放位置。
                    final target = _ratioToDuration();
                    setState(() => _dragging = false);
                    widget.onSeek?.call(target);
                  }
                : null,
            onHorizontalDragCancel: _interactive
                ? () => setState(() => _dragging = false)
                : null,
            onTapUp: _interactive
                ? (details) {
                    final r = (details.localPosition.dx / width).clamp(
                      0.0,
                      1.0,
                    );
                    widget.onSeek?.call(
                      Duration(
                        milliseconds: (widget.duration.inMilliseconds * r)
                            .round(),
                      ),
                    );
                  }
                : null,
            child: SizedBox(
              height: AppTokens.controlHit,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  // 轨道：未缓冲段
                  Container(
                    height: trackHeight,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    ),
                  ),
                  // 轨道：已缓冲段
                  AnimatedContainer(
                    duration: AppTokens.durationBase,
                    curve: AppTokens.curveEnter,
                    width: bufferedWidth,
                    height: trackHeight,
                    decoration: BoxDecoration(
                      color: appColors.progressBuffered,
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    ),
                  ),
                  // 轨道：已播放段
                  AnimatedContainer(
                    duration: _dragging
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: AppTokens.curveEnter,
                    width: ratio * width,
                    height: trackHeight,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                    ),
                  ),
                  // 圆点
                  AnimatedPositioned(
                    duration: _dragging
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: AppTokens.curveEnter,
                    left: ratio * width - thumbSize / 2,
                    child: AnimatedContainer(
                      duration: AppTokens.durationFast,
                      curve: AppTokens.curveEnter,
                      width: showThumb ? thumbSize : 0,
                      height: showThumb ? thumbSize : 0,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
