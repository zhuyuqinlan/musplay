import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/video_comment.dart';

/// 视频评论页面状态。
class VideoCommentsState {
  const VideoCommentsState({
    this.items = const [],
    this.page = 1,
    this.total = 0,
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<VideoComment> items;
  final int page;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String? loadMoreError;

  VideoCommentsState copyWith({
    List<VideoComment>? items,
    int? page,
    int? total,
    bool? hasMore,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return VideoCommentsState(
      items: items ?? this.items,
      page: page ?? this.page,
      total: total ?? this.total,
      hasMore: hasMore ?? this.hasMore,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
    );
  }
}

/// 视频评论控制器（只读浏览，页码分页）。
class VideoCommentsController extends AsyncNotifier<VideoCommentsState> {
  VideoCommentsController(this.aid);

  final int aid;

  Future<VideoCommentsState> _fetch() async {
    final page = await ref
        .read(videoRepositoryProvider)
        .getVideoComments(aid: aid);
    return VideoCommentsState(
      items: List.unmodifiable(page.items),
      page: page.page,
      total: page.total,
      hasMore: page.hasMore,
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
          .getVideoComments(aid: aid, page: current.page + 1);
      final seen = current.items.map((item) => item.rpid).toSet();
      final merged = [
        ...current.items,
        ...next.items.where((item) => seen.add(item.rpid)),
      ];
      state = AsyncData(
        current.copyWith(
          items: List.unmodifiable(merged),
          page: next.page,
          total: next.total,
          hasMore: next.hasMore,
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
    );
