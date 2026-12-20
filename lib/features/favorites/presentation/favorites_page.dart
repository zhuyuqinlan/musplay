import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/cache_task.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/login_page.dart';
import '../../cache/application/cache_controller.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/library_widgets.dart';
import '../application/favorites_controller.dart';

/// 收藏夹页：Bilibili 收藏夹（即歌单，只展示设置中开启的收藏夹）。
class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: '收藏夹',
      subtitle: 'Bilibili 收藏夹 · 即歌单',
      trailing: IconButton(
        tooltip: '刷新',
        onPressed: () => ref.invalidate(favoritesControllerProvider),
        icon: const Icon(Icons.refresh_rounded),
      ),
      child: const _BilibiliFavoritesView(),
    );
  }
}

class _BilibiliFavoritesView extends ConsumerStatefulWidget {
  const _BilibiliFavoritesView();

  @override
  ConsumerState<_BilibiliFavoritesView> createState() =>
      _BilibiliFavoritesViewState();
}

class _BilibiliFavoritesViewState
    extends ConsumerState<_BilibiliFavoritesView> {
  final ScrollController _scrollController = ScrollController();
  bool _playing = false;
  bool _removing = false;
  bool _selectionMode = false;
  final Set<String> _selectedKeys = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels < position.maxScrollExtent - 240) return;
    final state = ref.read(favoritesControllerProvider).value;
    if (state == null ||
        !state.hasMore ||
        state.loadingMore ||
        state.loadMoreError != null) {
      return;
    }
    ref.read(favoritesControllerProvider.notifier).loadMore();
  }

  static String _videoKey(FavoriteVideo video) =>
      video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';

  void _enterSelectionMode() {
    setState(() {
      _selectionMode = true;
      _selectedKeys.clear();
    });
  }

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedKeys.isEmpty) return;
    setState(() {
      _selectionMode = false;
      _selectedKeys.clear();
    });
  }

  void _toggleSelection(FavoriteVideo video) {
    if (_removing) return;
    setState(() {
      final key = _videoKey(video);
      if (!_selectedKeys.add(key)) _selectedKeys.remove(key);
    });
  }

  void _toggleSelectAll(List<FavoriteVideo> items) {
    if (_removing) return;
    setState(() {
      final keys = items.map(_videoKey).toSet();
      if (keys.isNotEmpty && keys.every(_selectedKeys.contains)) {
        _selectedKeys.removeAll(keys);
      } else {
        _selectedKeys.addAll(keys);
      }
    });
  }

  Future<void> _removeSelected(
    FavoriteFolder folder,
    List<FavoriteVideo> videos,
  ) async {
    if (videos.isEmpty || _removing) return;
    final count = videos.length;
    final message = count == 1
        ? '将把「${videos.single.title.isEmpty ? '该视频' : videos.single.title}」移出当前收藏夹，并清除本地缓存。'
        : '将把选中的 $count 个视频移出当前收藏夹，并清除它们的本地缓存。';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移出收藏夹？'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing = true);
    try {
      await ref
          .read(favoritesControllerProvider.notifier)
          .removeVideos(videos, folderId: folder.mediaId);
      if (!mounted) return;
      setState(() {
        _removing = false;
        _selectionMode = false;
        _selectedKeys.clear();
      });
    } catch (error) {
      if (!mounted) return;
      final remaining =
          ref
              .read(favoritesControllerProvider)
              .value
              ?.items
              .map(_videoKey)
              .toSet() ??
          const <String>{};
      setState(() {
        _removing = false;
        _selectedKeys.removeWhere((key) => !remaining.contains(key));
      });
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('移出失败'),
          content: Text(errorMessageFor(error)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _playFolder(
    FavoriteFolder folder, {
    FavoriteVideo? start,
  }) async {
    if (_playing) return;
    setState(() => _playing = true);
    try {
      await ref
          .read(libraryActionsProvider)
          .playFavoriteFolder(
            mediaId: folder.mediaId,
            folderTitle: folder.title,
            startBvid: start?.bvid,
            startAid: start?.aid,
          );
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _playFavoriteFromList(
    FavoriteFolder folder,
    List<FavoriteVideo> videos,
    int index,
  ) async {
    if (_playing) return;
    setState(() => _playing = true);
    try {
      await ref
          .read(libraryActionsProvider)
          .playFavoriteVideos(
            videos,
            favoriteFolderId: folder.mediaId,
            startIndex: index,
          );
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            onAction: () => openLogin(context),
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
            if (!state.hasAnyFolder) {
              return const EmptyStateView(
                icon: Icons.folder_open_rounded,
                title: '还没有收藏夹',
                message: '在 Bilibili 上收藏视频后，会显示在这里。',
              );
            }
            final visibleFolders = state.folders;
            if (visibleFolders.isEmpty) {
              return EmptyStateView(
                icon: Icons.folder_off_outlined,
                title: '没有要展示的收藏夹',
                message: '已在设置中隐藏全部收藏夹，可前往「设置 → 主界面收藏夹」重新开启。',
                actionLabel: '去设置',
                onAction: () => context.go('/settings'),
              );
            }
            final selectedFolder = visibleFolders.firstWhere(
              (folder) => folder.mediaId == state.selectedFolderId,
              orElse: () => visibleFolders.first,
            );
            final selectedVideos = state.items
                .where((video) => _selectedKeys.contains(_videoKey(video)))
                .toList(growable: false);
            final allItemsSelected =
                state.items.isNotEmpty &&
                state.items.every(
                  (video) => _selectedKeys.contains(_videoKey(video)),
                );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.usingCache) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space3,
                      vertical: AppTokens.space2,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppTokens.space2),
                        Expanded(
                          child: Text(
                            '当前无网络，正在显示本地缓存的收藏夹内容',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTokens.space3),
                ],
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: visibleFolders.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: AppTokens.space2),
                    itemBuilder: (context, index) {
                      final folder = visibleFolders[index];
                      return ChoiceChip(
                        label: Text(
                          '${folder.title} · ${folder.mediaCount}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        selected: folder.mediaId == selectedFolder.mediaId,
                        onSelected: (selected) {
                          if (!selected || _removing) return;
                          _exitSelectionMode();
                          ref
                              .read(favoritesControllerProvider.notifier)
                              .selectFolder(folder);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                Wrap(
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _playing || _removing || state.items.isEmpty
                          ? null
                          : () => _playFolder(selectedFolder),
                      icon: _playing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.playlist_play_rounded, size: 20),
                      label: const Text('播放全部'),
                    ),
                    if (_selectionMode) ...[
                      OutlinedButton.icon(
                        onPressed: state.items.isEmpty || _removing
                            ? null
                            : () => _toggleSelectAll(state.items),
                        icon: Icon(
                          allItemsSelected
                              ? Icons.deselect_rounded
                              : Icons.select_all_rounded,
                          size: 20,
                        ),
                        label: Text(allItemsSelected ? '取消全选' : '全选'),
                      ),
                      OutlinedButton.icon(
                        onPressed: selectedVideos.isEmpty || _removing
                            ? null
                            : () => _removeSelected(
                                selectedFolder,
                                selectedVideos,
                              ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        icon: _removing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                        label: Text(
                          selectedVideos.isEmpty
                              ? '移出收藏夹'
                              : '移出收藏夹（${selectedVideos.length}）',
                        ),
                      ),
                      TextButton(
                        onPressed: _removing ? null : _exitSelectionMode,
                        child: const Text('取消'),
                      ),
                      Text(
                        '已选 ${selectedVideos.length} 首',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ] else ...[
                      OutlinedButton.icon(
                        onPressed: state.items.isEmpty
                            ? null
                            : _enterSelectionMode,
                        icon: const Icon(Icons.checklist_rounded, size: 20),
                        label: const Text('批量操作'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppTokens.space2),
                Expanded(
                  child: state.items.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.video_library_outlined,
                          title: '收藏夹是空的',
                          message: '该收藏夹里还没有可播放的视频。',
                        )
                      : ListView.builder(
                          controller: _scrollController,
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
                                    .read(favoritesControllerProvider.notifier)
                                    .loadMore(),
                              );
                            }
                            return _FavoriteVideoTile(
                              video: state.items[index],
                              folderId: selectedFolder.mediaId,
                              busy: _playing,
                              selectionMode: _selectionMode,
                              selected: _selectedKeys.contains(
                                _videoKey(state.items[index]),
                              ),
                              removing: _removing,
                              onToggleSelected: () =>
                                  _toggleSelection(state.items[index]),
                              onPlay: () => _playFavoriteFromList(
                                selectedFolder,
                                state.items,
                                index,
                              ),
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
  const _FavoriteVideoTile({
    required this.video,
    required this.folderId,
    required this.busy,
    required this.selectionMode,
    required this.selected,
    required this.removing,
    required this.onToggleSelected,
    required this.onPlay,
  });

  final FavoriteVideo video;
  final int folderId;
  final bool busy;
  final bool selectionMode;
  final bool selected;
  final bool removing;
  final VoidCallback onToggleSelected;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final tasks = ref.watch(cacheControllerProvider);
    final task = _cacheTaskForVideo(tasks, video);
    final routeId = video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';
    return LibraryListTile(
      leading: selectionMode
          ? Checkbox(
              value: selected,
              onChanged: removing ? null : (_) => onToggleSelected(),
            )
          : null,
      coverUrl: video.coverUrl,
      coverPath: video.coverPath,
      title: video.title.isEmpty ? '未命名视频' : video.title,
      subtitle: '${video.author} · ${_formatDuration(video.durationSeconds)}',
      selected: selectionMode && selected,
      onTap: selectionMode
          ? (removing ? null : onToggleSelected)
          : () {
              if (busy) return;
              onPlay();
            },
      trailing: selectionMode
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CacheButton(video: video, task: task, folderId: folderId),
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  onSelected: (value) async {
                    if (value == 'remove') {
                      await _removeFromFolder(context, ref);
                      return;
                    }
                    await _handleAction(
                      context,
                      actions,
                      value,
                      routeId,
                      folderId,
                    );
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'play', child: Text('立即播放')),
                    PopupMenuItem(value: 'next', child: Text('下一首播放')),
                    PopupMenuItem(value: 'queue', child: Text('加入队列')),
                    PopupMenuItem(value: 'detail', child: Text('查看详情')),
                    PopupMenuItem(value: 'remove', child: Text('移出收藏夹')),
                  ],
                  icon: const Icon(Icons.more_vert_rounded),
                ),
              ],
            ),
    );
  }

  Future<void> _removeFromFolder(BuildContext context, WidgetRef ref) async {
    final title = video.title.isEmpty ? '该视频' : video.title;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移出收藏夹？'),
        content: Text('将把「$title」移出当前收藏夹，并清除本地缓存。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(favoritesControllerProvider.notifier)
          .removeVideo(video, folderId: folderId);
    } catch (error) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('移出失败'),
          content: Text(errorMessageFor(error)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _handleAction(
    BuildContext context,
    LibraryActions actions,
    String action,
    String routeId,
    int folderId,
  ) async {
    if (action == 'detail') {
      context.push('/video/$routeId');
      return;
    }
    switch (action) {
      case 'play':
        await actions.playFavoriteVideo(video, favoriteFolderId: folderId);
      case 'next':
        await actions.enqueueEntry(
          bvid: video.bvid,
          aid: video.aid,
          favoriteFolderId: folderId,
          playNext: true,
        );
      case 'queue':
        await actions.enqueueEntry(
          bvid: video.bvid,
          aid: video.aid,
          favoriteFolderId: folderId,
        );
      default:
        return;
    }
  }
}

class _CacheButton extends ConsumerWidget {
  const _CacheButton({
    required this.video,
    required this.task,
    required this.folderId,
  });

  final FavoriteVideo video;
  final CacheTask? task;
  final int folderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final current = task;
    final localAudio =
        video.audioPath != null &&
        video.audioPath!.isNotEmpty &&
        File(video.audioPath!).existsSync();
    if (current == null && !(localAudio && video.audioPath != null)) {
      return IconButton(
        tooltip: '缓存到本地（离线播放）',
        onPressed: () => _startCache(context, ref),
        icon: const Icon(Icons.download_for_offline_outlined),
      );
    }
    if (current == null && localAudio) {
      return IconButton(
        tooltip: '已缓存 · 离线播放',
        onPressed: () async {
          await ref
              .read(libraryActionsProvider)
              .playFavoriteVideo(video, favoriteFolderId: folderId);
        },
        icon: Icon(Icons.offline_pin_rounded, color: colorScheme.primary),
      );
    }
    switch (current!.status) {
      case CacheStatus.completed:
        return IconButton(
          tooltip: '已缓存 · 离线播放',
          onPressed: () async {
            await ref
                .read(libraryActionsProvider)
                .playFavoriteVideo(video, favoriteFolderId: folderId);
          },
          icon: Icon(Icons.offline_pin_rounded, color: colorScheme.primary),
        );
      case CacheStatus.queued:
      case CacheStatus.caching:
        return Tooltip(
          message: '正在缓存…',
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  value: current.progress,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ),
        );
      case CacheStatus.paused:
        return IconButton(
          tooltip: '继续缓存',
          onPressed: () =>
              ref.read(cacheControllerProvider.notifier).resume(current.id),
          icon: const Icon(Icons.play_arrow_rounded),
        );
      case CacheStatus.failed:
        return IconButton(
          tooltip: '缓存失败，点击重试',
          onPressed: () =>
              ref.read(cacheControllerProvider.notifier).retry(current.id),
          icon: Icon(Icons.refresh_rounded, color: colorScheme.error),
        );
    }
  }

  Future<void> _startCache(BuildContext context, WidgetRef ref) async {
    await ref
        .read(libraryActionsProvider)
        .cacheFavoriteVideo(video, favoriteFolderId: folderId);
  }
}

CacheTask? _cacheTaskForVideo(List<CacheTask> tasks, FavoriteVideo video) {
  CacheTask? fallback;
  for (final task in tasks) {
    final matchesBvid = video.bvid.isNotEmpty && task.track.bvid == video.bvid;
    final matchesAid = video.aid > 0 && task.track.aid == video.aid;
    if (!matchesBvid && !matchesAid) continue;
    if (task.status == CacheStatus.completed) return task;
    fallback ??= task;
  }
  return fallback;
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
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppTokens.space4),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (errorMessage == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space4),
        child: Center(
          child: Text(
            '继续下滑自动加载更多',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space4),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '加载失败',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: AppTokens.space1),
            TextButton(onPressed: onTap, child: const Text('重试')),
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
