import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_tokens.dart';
import '../../features/player/presentation/player_binding.dart';
import '../../features/player/presentation/widgets/player_controls.dart';
import '../../features/player/presentation/widgets/player_cover.dart';
import '../../features/player/presentation/widgets/player_progress.dart';
import 'mini_player_controller.dart';

/// 桌面端 Mini Player：小窗口内只保留封面、标题、进度与核心控制。
class MiniPlayerView extends ConsumerWidget {
  const MiniPlayerView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space3,
            AppTokens.space3,
            AppTokens.space2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PlayerCover(
                    size: 50,
                    url: item?.coverUrl,
                    imagePath: item?.coverPath,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  const SizedBox(width: AppTokens.space3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item?.title ?? '未在播放',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item == null
                              ? '打开播放队列开始播放'
                              : item.author.isEmpty
                              ? item.qualityLabel
                              : '${item.author} · ${item.qualityLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '恢复完整窗口',
                    onPressed: () =>
                        ref.read(miniPlayerEnabledProvider.notifier).setEnabled(false),
                    icon: const Icon(Icons.open_in_full_rounded, size: 18),
                  ),
                ],
              ),
              const Spacer(),
              PlayerProgress(
                position: state.position,
                duration: state.duration,
                buffered: state.buffered,
                onSeek: binding.hasTrack ? binding.seek : null,
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PlayerIconButton(
                    tooltip: '上一首',
                    icon: Icons.skip_previous_rounded,
                    iconSize: 22,
                    onPressed: binding.onPrevious,
                  ),
                  const SizedBox(width: AppTokens.space4),
                  PlayerPlayButton(
                    playing: state.isPlaying,
                    loading: state.isBuffering,
                    size: 40,
                    onPressed: binding.onTogglePlay,
                  ),
                  const SizedBox(width: AppTokens.space4),
                  PlayerIconButton(
                    tooltip: '下一首',
                    icon: Icons.skip_next_rounded,
                    iconSize: 22,
                    onPressed: binding.onNext,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
