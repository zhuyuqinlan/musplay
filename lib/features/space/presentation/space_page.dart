import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/video_summary.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/add_to_playlist_dialog.dart';
import '../../library/presentation/library_widgets.dart';
import '../application/space_videos_provider.dart';

/// UP 主空间投稿列表。
class SpacePage extends ConsumerWidget {
  const SpacePage({super.key, required this.mid});

  final int mid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final async = ref.watch(spaceVideosProvider(mid));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: Text('UP 主投稿', style: theme.textTheme.titleMedium),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () => ref.invalidate(spaceVideosProvider(mid)),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: async.when(
        loading: () => const LoadingStateView(label: '正在加载 UP 主投稿…'),
        error: (error, stackTrace) => ErrorStateView(
          message: errorMessageFor(error),
          onRetry: () => ref.invalidate(spaceVideosProvider(mid)),
        ),
        data: (page) {
          if (page.items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.video_library_outlined,
              title: '没有可显示的投稿',
              message: '该 UP 主暂无公开视频投稿，或需要登录后查看。',
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  AppTokens.space2,
                  AppTokens.space4,
                  AppTokens.space8,
                ),
                itemCount: page.items.length,
                itemBuilder: (context, index) =>
                    _SpaceVideoTile(video: page.items[index]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SpaceVideoTile extends ConsumerWidget {
  const _SpaceVideoTile({required this.video});

  final VideoSummary video;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final routeId = video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';
    return LibraryListTile(
      coverUrl: video.coverUrl,
      title: video.title.isEmpty ? '未命名视频' : video.title,
      subtitle:
          '${video.author.isEmpty ? 'UP 主' : video.author} · ${_formatDuration(video.durationSeconds)}',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) async {
          ActionResult result;
          switch (value) {
            case 'play':
              result = await actions.playEntry(
                bvid: video.bvid,
                aid: video.aid,
              );
            case 'queue':
              result = await actions.enqueueEntry(
                bvid: video.bvid,
                aid: video.aid,
              );
            case 'favorite':
              result = await actions.toggleFavoriteEntry(
                bvid: video.bvid,
                aid: video.aid,
              );
            case 'watchLater':
              result = await actions.addEntryToWatchLater(aid: video.aid);
            case 'playlist':
              try {
                final track = await actions.resolveTrack(
                  bvid: video.bvid,
                  aid: video.aid,
                );
                if (context.mounted) {
                  await showAddToPlaylistDialog(context, ref, track);
                }
                return;
              } catch (error) {
                result = ActionResult.failure(errorMessageFor(error));
              }
            default:
              return;
          }
          if (context.mounted) showActionResult(context, result);
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'play', child: Text('立即播放')),
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
          PopupMenuItem(value: 'favorite', child: Text('收藏到本地')),
          PopupMenuItem(value: 'watchLater', child: Text('加入稍后再看')),
          PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
        ],
      ),
    );
  }
}

String _formatDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final secs = (safe % 60).toString().padLeft(2, '0');
  if (minutes >= 60) {
    final hours = minutes ~/ 60;
    final remainder = (minutes % 60).toString().padLeft(2, '0');
    return '$hours:$remainder:$secs';
  }
  return '$minutes:$secs';
}
