import 'package:material_ui/material_ui.dart';

/// 桌面端底部播放控制栏。
///
/// 当前阶段仅展示空闲状态，播放控制将在第 3 阶段接入真实播放引擎后启用。
class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      height: 78,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.music_note_rounded,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '未在播放',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '播放器模块将在第 3 阶段接入',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: null,
            tooltip: '随机播放',
            icon: const Icon(Icons.shuffle_rounded),
          ),
          IconButton(
            onPressed: null,
            tooltip: '上一首',
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          IconButton.filled(
            onPressed: null,
            tooltip: '播放',
            icon: const Icon(Icons.play_arrow_rounded),
          ),
          IconButton(
            onPressed: null,
            tooltip: '下一首',
            icon: const Icon(Icons.skip_next_rounded),
          ),
          IconButton(
            onPressed: null,
            tooltip: '循环模式',
            icon: const Icon(Icons.repeat_rounded),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: null,
            tooltip: '播放队列',
            icon: const Icon(Icons.queue_music_rounded),
          ),
        ],
      ),
    );
  }
}
