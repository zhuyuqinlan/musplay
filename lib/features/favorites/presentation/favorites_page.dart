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
import '../../playlist/application/local_library_controller.dart';
import '../application/favorites_controller.dart';

/// 收藏夹页：Bilibili 收藏夹（需登录）与本地收藏。
class FavoritesPage extends ConsumerStatefulWidget {
  const FavoritesPage({super.key});

  @override
  ConsumerState<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends ConsumerState<FavoritesPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: '收藏夹',
      subtitle: '浏览 Bilibili 收藏夹与本地收藏的曲目',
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
                  icon: Icon(Icons.bookmarks_outlined, size: 18),
                  label: Text('Bilibili 收藏夹'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.favorite_outline_rounded, size: 18),
                  label: Text('本地收藏'),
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
                ? const _BilibiliFavoritesView()
                : const _LocalFavoritesView(),
          ),
        ],
      ),
    );
  }
}

class _BilibiliFavoritesView extends ConsumerWidget {
  const _BilibiliFavoritesView();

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
            icon: Icons.bookmarks_outlined,
            title: '登录后查看 Bilibili 收藏夹',
            message: '使用 Bilibili 账号登录后，可以浏览收藏夹内容并播放或加入队列。',
            actionLabel: '登录 Bilibili',
            onAction: () => context.push('/login'),
          );
        }
        final async = ref.watch(favoritesControllerProvider);
        return async.when(
          loading: () => const LoadingStateView(label: '正在加载收藏夹…'),
          error: (error, stackTrace) => ErrorStateView(
            message: errorMessageFor(error),
            onRetry: () => ref.invalidate(favoritesControllerProvider),
          ),
          data: (state) {
            if (state.folders.isEmpty) {
              return const EmptyStateView(
                icon: Icons.folder_open_rounded,
                title: '还没有收藏夹',
                message: '在 Bilibili 上收藏视频后，会显示在这里。',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: state.folders.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: AppTokens.space2),
                    itemBuilder: (context, index) {
                      final folder = state.folders[index];
                      return ChoiceChip(
                        label: Text(
                          '${folder.title} · ${folder.mediaCount}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        selected: folder.mediaId == state.selectedFolderId,
                        onSelected: (selected) {
                          if (!selected) return;
                          ref
                              .read(favoritesControllerProvider.notifier)
                              .selectFolder(folder);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                Expanded(
                  child: state.items.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.video_library_outlined,
                          title: '收藏夹是空的',
                          message: '该收藏夹里还没有可播放的视频。',
                        )
                      : ListView.builder(
                          itemCount:
                              state.items.length +
                              (state.hasMore || state.loadMoreError != null
                                  ? 1
                                  : 0),
                          itemBuilder: (context, index) {
                            if (index >= state.items.length) {
                              return _LoadMoreFooter(
                                loading: state.loadingMore,
                                errorMessage: state.loadMoreError,
                                onTap: () => ref
                                    .read(
                                      favoritesControllerProvider.notifier,
                                    )
                                    .loadMore(),
                              );
                            }
                            return _FavoriteVideoTile(
                              video: state.items[index],
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _FavoriteVideoTile extends ConsumerWidget {
  const _FavoriteVideoTile({required this.video});

  final FavoriteVideo video;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final routeId = video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';
    return LibraryListTile(
      coverUrl: video.coverUrl,
      title: video.title.isEmpty ? '未命名视频' : video.title,
      subtitle:
          '${video.author} · ${_formatDuration(video.durationSeconds)}',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        onSelected: (value) => _handleAction(context, ref, actions, value),
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'play', child: Text('立即播放')),
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
          PopupMenuItem(value: 'watchLater', child: Text('加入稍后再看')),
          PopupMenuItem(value: 'favorite', child: Text('收藏到本地')),
          PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
        ],
        icon: const Icon(Icons.more_vert_rounded),
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    LibraryActions actions,
    String action,
  ) async {
    ActionResult result;
    switch (action) {
      case 'play':
        result = await actions.playEntry(bvid: video.bvid, aid: video.aid);
      case 'queue':
        result = await actions.enqueueEntry(bvid: video.bvid, aid: video.aid);
      case 'watchLater':
        result = await actions.addEntryToWatchLater(aid: video.aid);
      case 'favorite':
        result = await actions.toggleFavoriteEntry(
          bvid: video.bvid,
          aid: video.aid,
        );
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
  }
}

class _LocalFavoritesView extends ConsumerWidget {
  const _LocalFavoritesView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(localLibraryControllerProvider);
    final tracks = library.favorites;
    if (tracks.isEmpty) {
      return const EmptyStateView(
        icon: Icons.favorite_outline_rounded,
        title: '还没有本地收藏',
        message: '在视频详情、收藏夹或历史中点击「收藏到本地」，即可在这里查看。',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ListActionsHeader(tracks: tracks),
        const SizedBox(height: AppTokens.space2),
        Expanded(
          child: ListView.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) => _LocalFavoriteTile(
              track: tracks[index],
            ),
          ),
        ),
      ],
    );
  }
}

class _ListActionsHeader extends ConsumerWidget {
  const _ListActionsHeader({required this.tracks});

  final List<StoredTrack> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    return Wrap(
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
    );
  }
}

class _LocalFavoriteTile extends ConsumerWidget {
  const _LocalFavoriteTile({required this.track});

  final StoredTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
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
              await showAddToPlaylistDialog(context, ref, track);
              return;
            case 'unfavorite':
              result = await actions.toggleFavoriteTrack(track);
            default:
              return;
          }
          if (context.mounted) showActionResult(context, result);
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
          PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
          PopupMenuItem(value: 'unfavorite', child: Text('取消收藏')),
        ],
      ),
    );
  }
}

class _LoadMoreFooter extends StatelessWidget {
  const _LoadMoreFooter({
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

String _formatDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final secs = (safe % 60).toString().padLeft(2, '0');
  return '$minutes:$secs';
}
