import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/bilibili_constants.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/json_utils.dart';
import '../../../data/models/video_detail.dart';
import '../../../data/models/video_detail_bundle.dart';
import '../../auth/application/auth_controller.dart';
import '../../favorites/application/favorites_controller.dart';
import '../../favorites/presentation/add_to_favorites_dialog.dart';
import '../../library/application/library_actions_controller.dart';
import '../../player/presentation/widgets/video_comments_panel.dart';
import '../application/video_detail_providers.dart';

/// 视频详情与可用音频流页面。
class VideoDetailPage extends ConsumerStatefulWidget {
  const VideoDetailPage({super.key, required this.routeId, this.page});

  final String routeId;
  final int? page;

  @override
  ConsumerState<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends ConsumerState<VideoDetailPage> {
  bool _busy = false;

  /// 页面滚动后顶栏铺实底，避免内容与返回按钮重叠后看不清。
  bool _scrolled = false;

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    final scrolled =
        metrics.axis == Axis.vertical &&
        metrics.hasContentDimensions &&
        metrics.pixels > AppTokens.space2;
    if (scrolled != _scrolled) {
      setState(() => _scrolled = scrolled);
    }
    return false;
  }

  Future<void> _perform(
    Future<ActionResult> Function(LibraryActions) action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(ref.read(libraryActionsProvider));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _playNow(VideoDetailBundle bundle) => _perform(
    (actions) => actions.playDetailBundle(bundle, page: widget.page),
  );

  Future<void> _addToQueue(VideoDetailBundle bundle) => _perform(
    (actions) => actions.enqueueDetailBundle(bundle, page: widget.page),
  );

  Future<void> _playNext(VideoDetailBundle bundle) => _perform(
    (actions) =>
        actions.enqueueDetailBundle(bundle, page: widget.page, playNext: true),
  );

  Future<void> _addToFavorites(VideoDetailBundle bundle) async {
    final aid = bundle.detail.aid;
    if (aid <= 0) return;
    await showAddToFavoritesDialog(context, ref, aid: aid);
  }

  @override
  Widget build(BuildContext context) {
    final query = VideoDetailQuery(widget.routeId, page: widget.page);
    final async = ref.watch(videoDetailProvider(query));
    final loggedIn = ref.watch(authControllerProvider).value is AuthLoggedIn;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _scrolled
            ? theme.scaffoldBackgroundColor
            : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: Border(
          bottom: BorderSide(
            color: _scrolled
                ? colorScheme.outlineVariant.withValues(alpha: 0.6)
                : Colors.transparent,
          ),
        ),
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/search');
            }
          },
        ),
        title: Text(
          '视频详情',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.invalidate(videoDetailProvider(query));
              final aid = async.value?.detail.aid;
              if (aid != null && aid > 0) {
                ref.invalidate(videoFavoriteFoldersProvider(aid));
              }
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: _handleScroll,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => _DetailError(
            message: errorMessageFor(error),
            onRetry: () => ref.invalidate(videoDetailProvider(query)),
          ),
          data: (bundle) {
            final hasStreams = bundle.playUrl.bestAudio != null;
            return _DetailBody(
              bundle: bundle,
              routeId: widget.routeId,
              page: widget.page,
              hasStreams: hasStreams,
              busy: _busy,
              onAddToFavorites: loggedIn ? () => _addToFavorites(bundle) : null,
              onPlayNow: hasStreams ? () => _playNow(bundle) : null,
              onAddToQueue: hasStreams ? () => _addToQueue(bundle) : null,
              onPlayNext: hasStreams ? () => _playNext(bundle) : null,
            );
          },
        ),
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 46,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 14),
              Text(
                '无法加载视频信息',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.bundle,
    required this.routeId,
    required this.page,
    required this.hasStreams,
    required this.busy,
    this.onAddToFavorites,
    this.onPlayNow,
    this.onAddToQueue,
    this.onPlayNext,
  });

  final VideoDetailBundle bundle;
  final String routeId;
  final int? page;
  final bool hasStreams;
  final bool busy;
  final VoidCallback? onAddToFavorites;
  final VoidCallback? onPlayNow;
  final VoidCallback? onAddToQueue;
  final VoidCallback? onPlayNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = bundle.detail;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final cover = _DetailCover(url: detail.coverUrl);
                  final info = _DetailInfo(detail: detail);
                  if (!wide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [cover, const SizedBox(height: 18), info],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 340, child: cover),
                      const SizedBox(width: 24),
                      Expanded(child: info),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppTokens.space5),
              if (onAddToFavorites != null) ...[
                Wrap(
                  spacing: AppTokens.space2,
                  runSpacing: AppTokens.space2,
                  children: [
                    _FavoriteActionButton(
                      aid: detail.aid,
                      onPressed: onAddToFavorites!,
                    ),
                  ],
                ),
                const SizedBox(height: AppTokens.space8),
              ],
              if (detail.pages.length > 1) ...[
                const SizedBox(height: AppTokens.space8),
                _SectionTitle(
                  title: '分 P 选择',
                  subtitle: '共 ${detail.pages.length} 个分 P，切换后将重新解析音频流',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in detail.pages)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: ChoiceChip(
                          label: Text(
                            'P${item.page} · ${item.part.isEmpty ? '分 P ${item.page}' : item.part}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: item.cid == bundle.selectedCid,
                          onSelected: (selected) {
                            if (!selected || item.cid == bundle.selectedCid) {
                              return;
                            }
                            context.pushReplacement(
                              '/video/$routeId?p=${item.page}',
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppTokens.space8),
              if (hasStreams) ...[
                _AudioSectionHeader(
                  busy: busy,
                  onPlayNow: onPlayNow,
                  onAddToQueue: onAddToQueue,
                  onPlayNext: onPlayNext,
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '默认使用最佳音质。音频流地址有效期约 2 小时，过期后会自动重新解析。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                const _EmptyStreamsCard(),
              const SizedBox(height: AppTokens.space8),
              DeferredVideoCommentsPanel(aid: detail.aid, embedded: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoriteActionButton extends ConsumerWidget {
  const _FavoriteActionButton({required this.aid, required this.onPressed});

  final int aid;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foldersAsync = ref.watch(videoFavoriteFoldersProvider(aid));
    final isFavorited =
        foldersAsync.value?.any((folder) => folder.containsVideo) ?? false;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(
        isFavorited
            ? Icons.bookmark_added_rounded
            : Icons.bookmark_add_outlined,
        size: 18,
      ),
      label: Text(isFavorited ? '已收藏' : '加入收藏夹'),
    );
  }
}

class _DetailCover extends StatelessWidget {
  const _DetailCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: url.isEmpty
            ? Container(
                color: colorScheme.surfaceContainerHighest,
                child: Icon(
                  Icons.music_video_outlined,
                  size: 40,
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                headers: BilibiliConstants.streamHeaders,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: colorScheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    color: colorScheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _DetailInfo extends StatelessWidget {
  const _DetailInfo({required this.detail});

  final VideoDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          detail.title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: detail.ownerMid > 0
              ? () => context.push('/space/${detail.ownerMid}')
              : null,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          child: Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: detail.ownerFace.isEmpty
                      ? Container(
                          color: colorScheme.secondaryContainer,
                          child: Icon(
                            Icons.person_rounded,
                            size: 18,
                            color: colorScheme.onSecondaryContainer,
                          ),
                        )
                      : Image.network(
                          detail.ownerFace,
                          fit: BoxFit.cover,
                          headers: BilibiliConstants.streamHeaders,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                color: colorScheme.secondaryContainer,
                                child: Icon(
                                  Icons.person_rounded,
                                  size: 18,
                                  color: colorScheme.onSecondaryContainer,
                                ),
                              ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.ownerName.isEmpty ? '未知 UP 主' : detail.ownerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'UP 主',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.space1),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetaPill(
              icon: Icons.play_circle_outline_rounded,
              label: '${_formatCount(detail.viewCount)} 播放',
            ),
            _MetaPill(
              icon: Icons.schedule_rounded,
              label: formatDuration(detail.durationSeconds),
            ),
            _MetaPill(
              icon: Icons.video_library_outlined,
              label: '${detail.pages.length} 个分 P',
            ),
          ],
        ),
        if (detail.description.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            detail.description,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _AudioSectionHeader extends StatelessWidget {
  const _AudioSectionHeader({
    required this.busy,
    this.onPlayNow,
    this.onAddToQueue,
    this.onPlayNext,
  });

  final bool busy;
  final VoidCallback? onPlayNow;
  final VoidCallback? onAddToQueue;
  final VoidCallback? onPlayNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '音频播放',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '默认使用最佳音质播放',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: AppTokens.space3,
      runSpacing: AppTokens.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: busy ? null : onPlayNext,
          icon: const Icon(Icons.skip_next_rounded, size: 18),
          label: const Text('下一首播放'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : onAddToQueue,
          icon: const Icon(Icons.playlist_add_rounded, size: 18),
          label: const Text('加入队列'),
        ),
        FilledButton.icon(
          onPressed: busy ? null : onPlayNow,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.play_arrow_rounded, size: 20),
          label: const Text('立即播放'),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock,
              const SizedBox(height: AppTokens.space3),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: AppTokens.space4),
            actions,
          ],
        );
      },
    );
  }
}

class _EmptyStreamsCard extends StatelessWidget {
  const _EmptyStreamsCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Row(
          children: [
            Icon(
              Icons.music_off_outlined,
              size: 30,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '该视频未返回可用音频流',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '可能需要登录或相应会员权限，或该视频没有伴音轨道。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCount(int count) {
  if (count >= 100000000) {
    return '${(count / 100000000).toStringAsFixed(1)} 亿';
  }
  if (count >= 10000) {
    return '${(count / 10000).toStringAsFixed(1)} 万';
  }
  return '$count';
}
