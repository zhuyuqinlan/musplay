import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/add_to_playlist_dialog.dart';
import '../../library/presentation/library_widgets.dart';
import '../../playlist/application/local_library_controller.dart';
import '../application/history_controller.dart';

/// 历史页：本地最近播放与 Bilibili 观看历史。
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: '历史',
      subtitle: '本地最近播放与 Bilibili 观看历史',
      trailing: IconButton(
        tooltip: '刷新',
        onPressed: () {
          if (_tab == 0) {
            // 本地记录为同步状态，无需刷新
          } else {
            ref.read(historyControllerProvider.notifier).refresh();
          }
        },
        icon: const Icon(Icons.refresh_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.history_rounded, size: 18),
                  label: Text('最近播放'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.public_rounded, size: 18),
                  label: Text('Bilibili 历史'),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (selection) =>
                  setState(() => _tab = selection.first),
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          Expanded(
            child: _tab == 0
                ? const _RecentHistoryView()
                : const _BilibiliHistoryView(),
          ),
        ],
      ),
    );
  }
}

class _RecentHistoryView extends ConsumerWidget {
  const _RecentHistoryView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(localLibraryControllerProvider);
    final recent = library.recent;
    if (recent.isEmpty) {
      return const EmptyStateView(
        icon: Icons.history_toggle_off_rounded,
        title: '还没有最近播放',
        message: '播放任意视频或本地音乐后，会自动记录在这里。',
      );
    }
    final actions = ref.read(libraryActionsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppTokens.space2,
          runSpacing: AppTokens.space2,
          children: [
            FilledButton.tonalIcon(
              onPressed: () async {
                final result = await actions.playStoredTracks([
                  for (final item in recent) item.track,
                ]);
                if (context.mounted) showActionResult(context, result);
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('播放全部'),
            ),
            OutlinedButton.icon(
              onPressed: () => _clearRecent(context, ref),
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('清空记录'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space2),
        Expanded(
          child: ListView.builder(
            itemCount: recent.length,
            itemBuilder: (context, index) {
              final item = recent[index];
              final track = item.track;
              return LibraryListTile(
                coverUrl: track.coverUrl,
                title: track.title,
                subtitle:
                    '${track.author.isEmpty ? '未知 UP 主' : track.author} · ${track.qualityLabel}'
                    '${track.isLocal ? ' · 本地' : ''} · ${_formatPlayedAt(item.playedAtMs)}',
                onTap: () async {
                  final result = await actions.playStoredTrack(track);
                  if (context.mounted) showActionResult(context, result);
                },
                trailing: PopupMenuButton<String>(
                  tooltip: '更多操作',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (value) async {
                    ActionResult result;
                    switch (value) {
                      case 'queue':
                        result = await actions.enqueueStoredTrack(track);
                      case 'playlist':
                        await showAddToPlaylistDialog(context, ref, track);
                        return;
                      case 'favorite':
                        result = await actions.toggleFavoriteTrack(track);
                      default:
                        return;
                    }
                    if (context.mounted) showActionResult(context, result);
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'queue', child: Text('加入队列')),
                    const PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
                    PopupMenuItem(
                      value: 'favorite',
                      child: Text(
                        library.isFavorite(track.id) ? '取消本地收藏' : '收藏到本地',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _clearRecent(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空最近播放？'),
        content: const Text('将清除本机保存的最近播放记录，不影响播放列表与收藏。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(localLibraryControllerProvider.notifier).clearRecent();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('已清空最近播放')));
    }
  }
}

class _BilibiliHistoryView extends ConsumerWidget {
  const _BilibiliHistoryView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authControllerProvider);
    return authAsync.when(
      loading: () => const LoadingStateView(label: '正在检查登录状态…'),
      error: (error, stackTrace) => ErrorStateView(
        message: errorMessageFor(error),
        onRetry: () => ref.read(authControllerProvider.notifier).refresh(),
      ),
      data: (auth) {
        if (auth is! AuthLoggedIn) {
          return EmptyStateView(
            icon: Icons.history_rounded,
            title: '登录后查看 Bilibili 观看历史',
            message: '登录 Bilibili 账号后，可以同步最近的观看记录并继续播放。',
            actionLabel: '登录 Bilibili',
            onAction: () => context.push('/login'),
          );
        }
        final async = ref.watch(historyControllerProvider);
        return async.when(
          loading: () => const LoadingStateView(label: '正在加载观看历史…'),
          error: (error, stackTrace) => ErrorStateView(
            message: errorMessageFor(error),
            onRetry: () => ref.invalidate(historyControllerProvider),
          ),
          data: (state) {
            if (state.items.isEmpty) {
              return const EmptyStateView(
                icon: Icons.history_rounded,
                title: '暂无观看历史',
                message: '在 Bilibili 观看视频后，会同步显示在这里。',
              );
            }
            return ListView.builder(
              itemCount:
                  state.items.length +
                  (state.hasMore || state.loadMoreError != null ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= state.items.length) {
                  return _HistoryLoadMoreFooter(
                    loading: state.loadingMore,
                    errorMessage: state.loadMoreError,
                    onTap: () => ref
                        .read(historyControllerProvider.notifier)
                        .loadMore(),
                  );
                }
                return _HistoryTile(item: state.items[index]);
              },
            );
          },
        );
      },
    );
  }
}

class _HistoryTile extends ConsumerWidget {
  const _HistoryTile({required this.item});

  final BilibiliHistoryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final routeId = item.bvid.isNotEmpty ? item.bvid : 'av${item.aid}';
    final progress = item.progressSeconds > 0
        ? ' · 看到 ${_formatSeconds(item.progressSeconds)}'
        : '';
    return LibraryListTile(
      coverUrl: item.coverUrl,
      title: item.title.isEmpty ? '未命名视频' : item.title,
      subtitle:
          '${item.author} · ${_formatSeconds(item.durationSeconds)}$progress'
          ' · ${_formatViewedAt(item.viewedAtSeconds)}',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) async {
          ActionResult result;
          switch (value) {
            case 'play':
              result = await actions.playEntry(
                bvid: item.bvid,
                aid: item.aid,
              );
            case 'queue':
              result = await actions.enqueueEntry(
                bvid: item.bvid,
                aid: item.aid,
              );
            case 'favorite':
              result = await actions.toggleFavoriteEntry(
                bvid: item.bvid,
                aid: item.aid,
              );
            case 'watchLater':
              result = await actions.addEntryToWatchLater(aid: item.aid);
            case 'playlist':
              try {
                final track = await actions.resolveTrack(
                  bvid: item.bvid,
                  aid: item.aid,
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

class _HistoryLoadMoreFooter extends StatelessWidget {
  const _HistoryLoadMoreFooter({
    required this.loading,
    required this.onTap,
    this.errorMessage,
  });

  final bool loading;
  final VoidCallback onTap;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space4),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (errorMessage != null) ...[
                    Text(
                      '加载失败',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space1),
                  ],
                  TextButton(
                    onPressed: onTap,
                    child: Text(errorMessage == null ? '加载更多' : '重试'),
                  ),
                ],
              ),
      ),
    );
  }
}

String _formatSeconds(int seconds) {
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

String _formatPlayedAt(int milliseconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}

String _formatViewedAt(int seconds) {
  if (seconds <= 0) return '未知时间';
  return _formatPlayedAt(seconds * 1000);
}
