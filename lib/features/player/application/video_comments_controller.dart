import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/provider_retry.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/video_comment.dart';

/// 视频评论页面状态。
class VideoCommentsState {
  const VideoCommentsState({
    this.items = const [],
    this.total = 0,
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreError,
    this.nextCursor = 0,
  });

  final List<VideoComment> items;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String? loadMoreError;
  final int nextCursor;

  VideoCommentsState copyWith({
    List<VideoComment>? items,
    int? total,
    bool? hasMore,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    int? nextCursor,
  }) {
    return VideoCommentsState(
      items: items ?? this.items,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
      nextCursor: nextCursor ?? this.nextCursor,
    );
  }
}

/// 视频评论控制器（只读浏览，游标分页）。
class VideoCommentsController extends AsyncNotifier<VideoCommentsState> {
  VideoCommentsController(this.aid);

  static const int _pageSize = 10;

  final int aid;

  Future<VideoCommentsState> _fetch() async {
    final page = await ref
        .read(videoRepositoryProvider)
        .getVideoComments(aid: aid, cursor: 0, pageSize: _pageSize);
    return VideoCommentsState(
      items: List.unmodifiable(page.items),
      total: page.total,
      hasMore: page.hasMore,
      nextCursor: page.nextCursor,
    );
  }

  @override
  Future<VideoCommentsState> build() => _fetch();

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) {
      return;
    }
    state = AsyncData(
      current.copyWith(loadingMore: true, clearLoadMoreError: true),
    );
    try {
      final next = await ref
          .read(videoRepositoryProvider)
          .getVideoComments(
            aid: aid,
            cursor: current.nextCursor,
            pageSize: _pageSize,
          );
      final seen = current.items.map((item) => item.rpid).toSet();
      final merged = [
        ...current.items,
        ...next.items.where((item) => seen.add(item.rpid)),
      ];
      final stalled =
          next.items.isNotEmpty && next.nextCursor == current.nextCursor;
      state = AsyncData(
        current.copyWith(
          items: List.unmodifiable(merged),
          total: next.total > 0 ? next.total : current.total,
          hasMore: next.hasMore && next.items.isNotEmpty && !stalled,
          nextCursor: next.nextCursor,
          loadingMore: false,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(
          loadingMore: false,
          loadMoreError: errorMessageFor(error),
        ),
      );
    }
  }
}

final videoCommentsProvider = AsyncNotifierProvider.autoDispose
    .family<VideoCommentsController, VideoCommentsState, int>(
      VideoCommentsController.new,
      retry: appProviderRetry,
    );
