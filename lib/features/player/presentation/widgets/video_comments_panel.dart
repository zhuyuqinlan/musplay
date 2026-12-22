import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../../../core/constants/bilibili_constants.dart';
import '../../../../core/utils/error_message.dart';
import '../../../../data/models/video_comment.dart';
import '../../application/video_comments_controller.dart';
import 'comment_message_text.dart';

/// 懒加载评论区：滚动到视口附近后才开始请求评论，避免详情页首屏等待评论加载。
///
/// [embedded] 为 true 时不带卡片容器与内部滚动，评论直接铺在页面自身的
/// 滚动视图里（如视频详情页）；默认 false 时保持独立的卡片式面板。
class DeferredVideoCommentsPanel extends StatefulWidget {
  const DeferredVideoCommentsPanel({
    super.key,
    required this.aid,
    this.embedded = false,
  });

  final int aid;
  final bool embedded;

  @override
  State<DeferredVideoCommentsPanel> createState() =>
      _DeferredVideoCommentsPanelState();
}

class _DeferredVideoCommentsPanelState
    extends State<DeferredVideoCommentsPanel> {
  ScrollPosition? _position;
  bool _activated = false;
  bool _checkScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_checkVisibility);
      _position = position;
      _position?.addListener(_checkVisibility);
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didUpdateWidget(covariant DeferredVideoCommentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aid != widget.aid) {
      _activated = false;
      _position?.removeListener(_checkVisibility);
      _position?.addListener(_checkVisibility);
      _scheduleVisibilityCheck();
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_checkVisibility);
    super.dispose();
  }

  void _scheduleVisibilityCheck() {
    if (_activated || _checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (_activated || !mounted || widget.aid <= 0) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final top = renderObject.localToGlobal(Offset.zero).dy;
    final bottom = top + renderObject.size.height;
    if (top < screenHeight + 160 && bottom > -160) {
      _position?.removeListener(_checkVisibility);
      setState(() => _activated = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.aid <= 0 || _activated) {
      return VideoCommentsPanel(aid: widget.aid, embedded: widget.embedded);
    }
    return _CommentsPlaceholder(
      icon: Icons.forum_outlined,
      title: '评论',
      message: '向下滚动加载评论。',
    );
  }
}

/// 视频详情页 / 音频播放页的 B 站评论区（只读浏览，不提供点赞 / 回复 / 输入）。
class VideoCommentsPanel extends ConsumerStatefulWidget {
  const VideoCommentsPanel({
    super.key,
    required this.aid,
    this.embedded = false,
  });

  final int aid;

  /// 嵌入模式：不带卡片容器与内部滚动，评论直接铺在页面滚动视图里。
  final bool embedded;

  @override
  ConsumerState<VideoCommentsPanel> createState() => _VideoCommentsPanelState();
}

class _VideoCommentsPanelState extends ConsumerState<VideoCommentsPanel> {
  final ScrollController _scrollController = ScrollController();
  bool _showBackToFirst = false;
  bool _loadCheckScheduled = false;
  OverlayEntry? _backToFirstOverlay;

  @override
  void initState() {
    super.initState();
    if (!widget.embedded) {
      _scrollController.addListener(_onScroll);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachParentScroll();
    // 页面可能在面板构建前就已滚过阈值（如切收藏夹），补一次初始同步。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.embedded) return;
      final position = _parentPosition;
      final show = position != null &&
          position.hasContentDimensions &&
          position.pixels > 120;
      if (show != _showBackToFirst) {
        setState(() => _showBackToFirst = show);
        _syncBackToFirstOverlay(show);
      }
    });
  }

  void _attachParentScroll() {
    if (!widget.embedded) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _parentPosition)) {
      _parentPosition?.removeListener(_onScroll);
      _parentPosition = position;
      _parentPosition?.addListener(_onScroll);
    }
  }

  @override
  void didUpdateWidget(covariant VideoCommentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedded != widget.embedded) {
      if (widget.embedded) {
        _scrollController.removeListener(_onScroll);
        _attachParentScroll();
      } else {
        _removeBackToFirstOverlay();
        _parentPosition?.removeListener(_onScroll);
        _parentPosition = null;
        _scrollController.addListener(_onScroll);
      }
    }
    if (oldWidget.aid != widget.aid) {
      _showBackToFirst = false;
      _removeBackToFirstOverlay();
      if (!widget.embedded && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      _scheduleLoadCheck();
    }
  }

  @override
  void dispose() {
    _removeBackToFirstOverlay();
    _parentPosition?.removeListener(_onScroll);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// 嵌入模式监听页面外层滚动视图；非嵌入模式监听内部滚动控制器。
  ScrollPosition? _parentPosition;

  /// 嵌入模式下用根 Overlay 悬浮「回到第一条」，使其常驻视口右下角，
  /// 不随页面内容滚动；非嵌入模式仍在面板内部的 Stack 中悬浮。
  void _syncBackToFirstOverlay(bool show) {
    if (!widget.embedded) return;
    if (!show) {
      _removeBackToFirstOverlay();
      return;
    }
    if (_backToFirstOverlay != null) return;
    _backToFirstOverlay = OverlayEntry(
      builder: (context) {
        final safeArea = MediaQuery.paddingOf(context);
        return Positioned(
          right: AppTokens.space3 + safeArea.right,
          bottom: AppTokens.space3 + safeArea.bottom,
          child: _BackToFirstButton(onPressed: _scrollToFirst),
        );
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Overlay.of(context, rootOverlay: true).insert(_backToFirstOverlay!);
    });
  }

  void _removeBackToFirstOverlay() {
    _backToFirstOverlay?.remove();
    _backToFirstOverlay = null;
  }

  void _onScroll() {
    _maybeLoadMore();
    final position = widget.embedded
        ? _parentPosition
        : (_scrollController.hasClients ? _scrollController.position : null);
    if (position == null || !position.hasContentDimensions) return;
    final shouldShow = position.pixels > 120;
    if (shouldShow != _showBackToFirst && mounted) {
      setState(() => _showBackToFirst = shouldShow);
      _syncBackToFirstOverlay(shouldShow);
    }
  }

  /// 滚动接近底部时自动加载下一页。
  void _maybeLoadMore() {
    final position = widget.embedded
        ? _parentPosition
        : (_scrollController.hasClients ? _scrollController.position : null);
    if (position == null || !position.hasContentDimensions) return;
    if (position.maxScrollExtent - position.pixels > 240) return;
    final state = ref.read(videoCommentsProvider(widget.aid)).value;
    if (state == null ||
        !state.hasMore ||
        state.loadingMore ||
        state.loadMoreError != null) {
      return;
    }
    ref.read(videoCommentsProvider(widget.aid).notifier).loadMore();
  }

  void _scheduleLoadCheck() {
    if (_loadCheckScheduled) return;
    _loadCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCheckScheduled = false;
      if (mounted) _maybeLoadMore();
    });
  }

  final GlobalKey _headerKey = GlobalKey();

  Future<void> _scrollToFirst() async {
    if (widget.embedded) {
      final context = _headerKey.currentContext;
      if (context != null) {
        await Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (widget.aid <= 0) {
      return _CommentsPlaceholder(
        icon: Icons.comment_outlined,
        title: '本地音频暂无 B 站评论',
        message: '播放 Bilibili 视频音频时可在这里浏览评论。',
      );
    }

    final aid = widget.aid;
    final async = ref.watch(videoCommentsProvider(aid));
    if (async.hasValue) _scheduleLoadCheck();
    final total = async.value?.total;
    final position = widget.embedded
        ? _parentPosition
        : (_scrollController.hasClients ? _scrollController.position : null);
    // 嵌入模式由 Overlay 常驻悬浮；此处仅用于非嵌入模式内部 Stack。
    final showBackToFirst =
        !widget.embedded &&
        _showBackToFirst &&
        position != null &&
        position.hasContentDimensions &&
        position.pixels > 120;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        AppTokens.space4,
        widget.embedded ? 0 : AppTokens.space4,
        AppTokens.space4,
        AppTokens.space3,
      ),
      child: Row(
        children: [
          Text(
            '评论',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          if (total != null)
            Text(
              '共 $total 条',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppTokens.radiusFull),
            ),
            child: Text(
              '仅浏览',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      // 嵌入模式：评论直接铺在页面滚动视图里，随页面滚动加载更多；
      // 「回到第一条」悬浮在评论块右下角。
      final state = async.value;
      Widget body;
      if (async.isLoading && (state == null || state.items.isEmpty)) {
        body = const _CommentsPlaceholder(
          loading: true,
          icon: Icons.forum_outlined,
          title: '正在加载评论…',
          message: '正在获取 Bilibili 评论，请稍候。',
        );
      } else if (async.hasError) {
        final error = async.error!;
        body = _CommentsPlaceholder(
          icon: Icons.error_outline_rounded,
          title: '无法加载评论',
          message: errorMessageFor(error),
          actionLabel: '重试',
          onAction: () => ref.invalidate(videoCommentsProvider(aid)),
        );
      } else if (state != null && state.items.isEmpty) {
        body = const _CommentsPlaceholder(
          icon: Icons.comment_outlined,
          title: '还没有评论',
          message: '该视频暂时没有可浏览的 B 站评论。',
        );
      } else if (state != null) {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < state.items.length; i++)
              _CommentTile(
                comment: state.items[i],
                showDivider: i < state.items.length - 1,
              ),
            if (state.hasMore ||
                state.loadingMore ||
                state.loadMoreError != null)
              _CommentsFooter(
                loading: state.loadingMore,
                errorMessage: state.loadMoreError,
                onTap: () =>
                    ref.read(videoCommentsProvider(aid).notifier).loadMore(),
              ),
          ],
        );
      } else {
        body = const SizedBox.shrink();
      }
      return Column(
        key: _headerKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: AppTokens.space2),
          body,
        ],
      );
    }

    return _CommentsSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Divider(
            height: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: async.when(
                    loading: () => const _CommentsPlaceholder(
                      loading: true,
                      icon: Icons.forum_outlined,
                      title: '正在加载评论…',
                      message: '正在获取 Bilibili 评论，请稍候。',
                    ),
                    error: (error, stackTrace) => _CommentsPlaceholder(
                      icon: Icons.error_outline_rounded,
                      title: '无法加载评论',
                      message: errorMessageFor(error),
                      actionLabel: '重试',
                      onAction: () =>
                          ref.invalidate(videoCommentsProvider(aid)),
                    ),
                    data: (state) {
                      if (state.items.isEmpty) {
                        return const _CommentsPlaceholder(
                          icon: Icons.comment_outlined,
                          title: '还没有评论',
                          message: '该视频暂时没有可浏览的 B 站评论。',
                        );
                      }
                      final showFooter =
                          state.hasMore ||
                          state.loadingMore ||
                          state.loadMoreError != null;
                      return ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.only(
                          bottom: AppTokens.space2,
                        ),
                        itemCount: state.items.length + (showFooter ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= state.items.length) {
                            return _CommentsFooter(
                              loading: state.loadingMore,
                              errorMessage: state.loadMoreError,
                              onTap: () => ref
                                  .read(videoCommentsProvider(aid).notifier)
                                  .loadMore(),
                            );
                          }
                          final isLast =
                              index == state.items.length - 1 && !showFooter;
                          return _CommentTile(
                            comment: state.items[index],
                            showDivider: !isLast,
                          );
                        },
                      );
                    },
                  ),
                ),
                if (showBackToFirst)
                  Positioned(
                    right: AppTokens.space3,
                    bottom: AppTokens.space3,
                    child: _BackToFirstButton(onPressed: _scrollToFirst),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackToFirstButton extends StatelessWidget {
  const _BackToFirstButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '回到第一条评论',
      child: FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: const Icon(Icons.vertical_align_top_rounded, size: 18),
        label: const Text('回到第一条'),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

class _CommentsSurface extends StatelessWidget {
  const _CommentsSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: child,
    );
  }
}

class _CommentsPlaceholder extends StatelessWidget {
  const _CommentsPlaceholder({
    required this.icon,
    required this.title,
    required this.message,
    this.loading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool loading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(icon, size: 36, color: colorScheme.outlineVariant),
            const SizedBox(height: AppTokens.space3),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppTokens.space1),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppTokens.space3),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.showDivider});

  final VideoComment comment;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final message = comment.message.isEmpty ? '（无文字内容）' : comment.message;
    final metaStyle = theme.textTheme.labelSmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space3,
            AppTokens.space4,
            AppTokens.space3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CommentAvatar(url: comment.avatarUrl, size: 40),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    CommentMessageText(
                      message: message,
                      emotes: comment.emotes,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Row(
                      children: [
                        Text(
                          _formatCommentTime(comment.createdAtSeconds),
                          style: metaStyle,
                        ),
                        const Spacer(),
                        Icon(
                          Icons.thumb_up_alt_outlined,
                          size: 15,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text('${comment.likeCount}', style: metaStyle),
                        if (comment.replyCount > 0) ...[
                          const SizedBox(width: AppTokens.space3),
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text('回复 ${comment.replyCount}', style: metaStyle),
                        ],
                      ],
                    ),
                    if (comment.replies.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.space2 + 2),
                      _ReplyPreviewBox(replies: comment.replies),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: AppTokens.space4 + 40 + AppTokens.space3,
            endIndent: AppTokens.space4,
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
      ],
    );
  }
}

class _ReplyPreviewBox extends StatelessWidget {
  const _ReplyPreviewBox({required this.replies});

  final List<VideoComment> replies;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space3,
        AppTokens.space2 + 2,
        AppTokens.space3,
        AppTokens.space2 + 2,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < replies.length; i++) ...[
            if (i > 0) const SizedBox(height: AppTokens.space2 + 2),
            _PreviewReply(comment: replies[i]),
          ],
        ],
      ),
    );
  }
}

class _PreviewReply extends StatelessWidget {
  const _PreviewReply({required this.comment});

  final VideoComment comment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final message = comment.message.isEmpty ? '（无文字内容）' : comment.message;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CommentAvatar(url: comment.avatarUrl, size: 22),
        const SizedBox(width: AppTokens.space2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      comment.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (comment.likeCount > 0) ...[
                    const SizedBox(width: AppTokens.space2),
                    Icon(
                      Icons.thumb_up_alt_outlined,
                      size: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${comment.likeCount}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              CommentMessageText(
                message: message,
                emotes: comment.emotes,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fallback = Container(
      color: colorScheme.secondaryContainer,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.5,
        color: colorScheme.onSecondaryContainer,
      ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: url.isEmpty
          ? fallback
          : Builder(
              builder: (context) {
                final cacheSize =
                    (size * MediaQuery.devicePixelRatioOf(context)).ceil();
                return Image.network(
                  url,
                  fit: BoxFit.cover,
                  headers: BilibiliConstants.streamHeaders,
                  cacheWidth: cacheSize,
                  cacheHeight: cacheSize,
                  errorBuilder: (context, error, stackTrace) => fallback,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      color: colorScheme.surfaceContainerHighest,
                    );
                  },
                );
              },
            ),
    );
  }
}

class _CommentsFooter extends StatelessWidget {
  const _CommentsFooter({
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
        padding: EdgeInsets.symmetric(vertical: AppTokens.space3),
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
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space3),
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
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '加载失败：$errorMessage',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: AppTokens.space1),
            TextButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCommentTime(int seconds) {
  if (seconds <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  final diff = DateTime.now().difference(date);
  if (diff.isNegative || diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
  if (diff.inHours < 24) return '${diff.inHours}小时前';
  if (diff.inDays < 30) return '${diff.inDays}天前';
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
