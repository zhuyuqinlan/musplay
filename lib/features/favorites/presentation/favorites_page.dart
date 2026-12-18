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
  bool _queueing = false;

  Future<void> _replaceQueue(FavoriteFolder folder) async {
    if (_queueing) return;
    setState(() => _queueing = true);
    final result = await ref
        .read(libraryActionsProvider)
        .playFavoriteFolder(
          mediaId: folder.mediaId,
          folderTitle: folder.title,
        );
    if (!mounted) return;
    setState(() => _queueing = false);
    showActionResult(context, result);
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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                Wrap(
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _queueing || state.items.isEmpty
                          ? null
                          : () => _replaceQueue(selectedFolder),
                      icon: _queueing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.playlist_play_rounded, size: 20),
                      label: const Text('覆盖播放队列'),
                    ),
                    Text(
                      '用整个收藏夹替换当前播放队列并开始播放',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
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
      subtitle: '${video.author} · ${_formatDuration(video.durationSeconds)}',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        onSelected: (value) => _handleAction(context, actions, value),
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'play', child: Text('立即播放')),
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
        ],
        icon: const Icon(Icons.more_vert_rounded),
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    LibraryActions actions,
    String action,
  ) async {
    ActionResult result;
    switch (action) {
      case 'play':
        result = await actions.playEntry(bvid: video.bvid, aid: video.aid);
      case 'queue':
        result = await actions.enqueueEntry(bvid: video.bvid, aid: video.aid);
      default:
        return;
    }
    if (context.mounted) showActionResult(context, result);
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
