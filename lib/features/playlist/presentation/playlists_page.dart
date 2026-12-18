import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/local_library.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/add_to_playlist_dialog.dart';
import '../../library/presentation/library_widgets.dart';
import '../application/local_library_controller.dart';
import '../application/watch_later_controller.dart';

/// 歌单页：本地播放列表与 Bilibili 稍后再看。
class PlaylistsPage extends ConsumerStatefulWidget {
  const PlaylistsPage({super.key});

  @override
  ConsumerState<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends ConsumerState<PlaylistsPage> {
  int _tab = 0;
  String? _openPlaylistId;

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(localLibraryControllerProvider);
    LocalPlaylist? openPlaylist;
    for (final playlist in library.playlists) {
      if (playlist.id == _openPlaylistId) openPlaylist = playlist;
    }
    if (_openPlaylistId != null && openPlaylist == null) {
      _openPlaylistId = null;
    }

    if (_tab == 0 && openPlaylist != null) {
      return _PlaylistDetailPage(
        playlist: openPlaylist,
        onBack: () => setState(() => _openPlaylistId = null),
      );
    }

    return PageScaffold(
      title: '歌单',
      subtitle: '本地播放列表、稍后再看与批量管理',
      trailing: IconButton(
        tooltip: '刷新',
        onPressed: () {
          if (_tab == 1) {
            ref.read(watchLaterControllerProvider.notifier).refresh();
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
                  icon: Icon(Icons.queue_music_rounded, size: 18),
                  label: Text('本地歌单'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.watch_later_outlined, size: 18),
                  label: Text('稍后再看'),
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
                ? _LocalPlaylistsView(
                    onOpenPlaylist: (playlist) {
                      setState(() => _openPlaylistId = playlist.id);
                    },
                  )
                : const _WatchLaterView(),
          ),
        ],
      ),
    );
  }
}

class _LocalPlaylistsView extends ConsumerWidget {
  const _LocalPlaylistsView({required this.onOpenPlaylist});

  final ValueChanged<LocalPlaylist> onOpenPlaylist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(localLibraryControllerProvider);
    final playlists = library.playlists;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => _createPlaylist(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('新建歌单'),
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        Expanded(
          child: playlists.isEmpty
              ? EmptyStateView(
                  icon: Icons.queue_music_rounded,
                  title: '还没有本地歌单',
                  message: '创建歌单后，可以在视频详情、收藏夹与历史中把曲目添加进来。',
                  actionLabel: '新建歌单',
                  onAction: () => _createPlaylist(context, ref),
                )
              : ListView.builder(
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    final cover = playlist.tracks.isEmpty
                        ? ''
                        : playlist.tracks.first.coverUrl;
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      margin: const EdgeInsets.only(bottom: AppTokens.space2),
                      child: LibraryListTile(
                        coverUrl: cover,
                        leadingIcon: Icons.queue_music_rounded,
                        title: playlist.name,
                        subtitle:
                            '${playlist.tracks.length} 首 · 更新于 ${_formatDate(playlist.updatedAtMs)}',
                        onTap: () => onOpenPlaylist(playlist),
                        trailing: PopupMenuButton<String>(
                          tooltip: '更多操作',
                          icon: const Icon(Icons.more_vert_rounded),
                          onSelected: (value) async {
                            if (value == 'rename') {
                              await _renamePlaylist(context, ref, playlist);
                            } else if (value == 'delete') {
                              await _deletePlaylist(context, ref, playlist);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'rename', child: Text('重命名')),
                            PopupMenuItem(value: 'delete', child: Text('删除歌单')),
                          ],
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

class _PlaylistDetailPage extends ConsumerWidget {
  const _PlaylistDetailPage({required this.playlist, required this.onBack});

  final LocalPlaylist playlist;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final tracks = playlist.tracks;
    return PageScaffold(
      title: playlist.name,
      subtitle: '${tracks.length} 首 · 更新于 ${_formatDate(playlist.updatedAtMs)}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '返回歌单列表',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) async {
              if (value == 'rename') {
                await _renamePlaylist(context, ref, playlist);
              } else if (value == 'delete') {
                final deleted = await _deletePlaylist(context, ref, playlist);
                if (deleted && context.mounted) {
                  onBack();
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('重命名')),
              PopupMenuItem(value: 'delete', child: Text('删除歌单')),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tracks.isNotEmpty)
            Wrap(
              spacing: AppTokens.space2,
              runSpacing: AppTokens.space2,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final result = await actions.playStoredTracks(tracks);
                    if (context.mounted) showActionResult(context, result);
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('播放全部'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final result = await actions.enqueueStoredTracks(tracks);
                    if (context.mounted) showActionResult(context, result);
                  },
                  icon: const Icon(Icons.playlist_add_rounded, size: 18),
                  label: const Text('全部加入队列'),
                ),
              ],
            ),
          const SizedBox(height: AppTokens.space2),
          Expanded(
            child: tracks.isEmpty
                ? EmptyStateView(
                    icon: Icons.music_note_rounded,
                    title: '歌单里还没有曲目',
                    message: '在视频详情、收藏夹或历史中选择「添加到歌单」，即可把曲目放进这个歌单。',
                    actionLabel: '去搜索视频',
                    onAction: () => context.go('/search'),
                  )
                : ListView.builder(
                    itemCount: tracks.length,
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return LibraryListTile(
                        coverUrl: track.coverUrl,
                        title: track.title,
                        subtitle:
                            '${track.author.isEmpty ? '未知 UP 主' : track.author} · ${track.qualityLabel}',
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
                                await showAddToPlaylistDialog(
                                  context,
                                  ref,
                                  track,
                                  initialPlaylistId: playlist.id,
                                );
                                return;
                              case 'favorite':
                                result = await actions.toggleFavoriteTrack(track);
                              case 'remove':
                                await ref
                                    .read(
                                      localLibraryControllerProvider.notifier,
                                    )
                                    .removeFromPlaylist(playlist.id, track.id);
                                result = const ActionResult.success('已从歌单移除');
                              default:
                                return;
                            }
                            if (context.mounted) {
                              showActionResult(context, result);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'queue', child: Text('加入队列')),
                            PopupMenuItem(value: 'playlist', child: Text('添加到其他歌单')),
                            PopupMenuItem(value: 'favorite', child: Text('收藏到本地')),
                            PopupMenuItem(value: 'remove', child: Text('从歌单移除')),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _WatchLaterView extends ConsumerWidget {
  const _WatchLaterView();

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
            icon: Icons.watch_later_outlined,
            title: '登录后查看稍后再看',
            message: '登录 Bilibili 账号后，可以浏览稍后再看列表并加入播放队列。',
            actionLabel: '登录 Bilibili',
            onAction: () => context.push('/login'),
          );
        }
        final async = ref.watch(watchLaterControllerProvider);
        return async.when(
          loading: () => const LoadingStateView(label: '正在加载稍后再看…'),
          error: (error, stackTrace) => ErrorStateView(
            message: errorMessageFor(error),
            onRetry: () => ref.invalidate(watchLaterControllerProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyStateView(
                icon: Icons.watch_later_outlined,
                title: '稍后再看是空的',
                message: '在视频详情、收藏夹或历史中选择「加入稍后再看」，即可在这里找到。',
              );
            }
            return ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => _WatchLaterTile(item: items[index]),
            );
          },
        );
      },
    );
  }
}

class _WatchLaterTile extends ConsumerWidget {
  const _WatchLaterTile({required this.item});

  final WatchLaterItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final routeId = item.bvid.isNotEmpty ? item.bvid : 'av${item.aid}';
    final progress = item.progressSeconds > 0
        ? ' · 看到 ${_formatDuration(item.progressSeconds)}'
        : '';
    return LibraryListTile(
      coverUrl: item.coverUrl,
      title: item.title.isEmpty ? '未命名视频' : item.title,
      subtitle:
          '${item.author} · ${_formatDuration(item.durationSeconds)}$progress',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) async {
          ActionResult result;
          switch (value) {
            case 'play':
              result = await actions.playEntry(bvid: item.bvid, aid: item.aid);
            case 'queue':
              result = await actions.enqueueEntry(bvid: item.bvid, aid: item.aid);
            case 'favorite':
              result = await actions.toggleFavoriteEntry(
                bvid: item.bvid,
                aid: item.aid,
              );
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
            case 'remove':
              final ok = await ref
                  .read(watchLaterControllerProvider.notifier)
                  .remove(item.aid);
              result = ok
                  ? const ActionResult.success('已从稍后再看移除')
                  : const ActionResult.failure('移除失败，请检查网络后重试');
            default:
              return;
          }
          if (context.mounted) showActionResult(context, result);
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'play', child: Text('立即播放')),
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
          PopupMenuItem(value: 'favorite', child: Text('收藏到本地')),
          PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
          PopupMenuItem(value: 'remove', child: Text('从稍后再看移除')),
        ],
      ),
    );
  }
}

Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
  final name = await _promptPlaylistName(context, title: '新建歌单');
  if (name == null) return;
  await ref.read(localLibraryControllerProvider.notifier).createPlaylist(name);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已创建歌单「$name」')));
  }
}

Future<void> _renamePlaylist(
  BuildContext context,
  WidgetRef ref,
  LocalPlaylist playlist,
) async {
  final name = await _promptPlaylistName(
    context,
    title: '重命名歌单',
    initial: playlist.name,
  );
  if (name == null) return;
  await ref
      .read(localLibraryControllerProvider.notifier)
      .renamePlaylist(playlist.id, name);
}

Future<bool> _deletePlaylist(
  BuildContext context,
  WidgetRef ref,
  LocalPlaylist playlist,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('删除歌单？'),
      content: Text('将删除歌单「${playlist.name}」及其中的曲目记录，不会删除 Bilibili 内容或本地文件。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  await ref
      .read(localLibraryControllerProvider.notifier)
      .deletePlaylist(playlist.id);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已删除歌单「${playlist.name}」')));
  }
  return true;
}

Future<String?> _promptPlaylistName(
  BuildContext context, {
  required String title,
  String? initial,
}) {
  final controller = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: '歌单名称',
            hintText: '例如：通勤路上',
          ),
          onSubmitted: (value) {
            final trimmed = value.trim();
            if (trimmed.isNotEmpty) Navigator.of(context).pop(trimmed);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final trimmed = controller.text.trim();
            if (trimmed.isNotEmpty) Navigator.of(context).pop(trimmed);
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

String _formatDate(int milliseconds) {
  if (milliseconds <= 0) return '未知时间';
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)}';
}

String _formatDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final secs = (safe % 60).toString().padLeft(2, '0');
  return '$minutes:$secs';
}
