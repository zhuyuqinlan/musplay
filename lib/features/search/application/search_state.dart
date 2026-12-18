import '../../../data/models/video_search_result.dart';

/// 搜索页面状态。
sealed class SearchState {
  const SearchState();
}

/// 初始状态。
final class SearchIdle extends SearchState {
  const SearchIdle();
}

/// 搜索中。
final class SearchLoading extends SearchState {
  const SearchLoading();
}

/// 已有搜索结果。
final class SearchLoaded extends SearchState {
  const SearchLoaded({
    required this.keyword,
    required this.result,
    this.loadingMore = false,
    this.errorMessage,
  });

  final String keyword;
  final VideoSearchResult result;
  final bool loadingMore;
  final String? errorMessage;
}

/// 搜索失败。
final class SearchError extends SearchState {
  const SearchError(this.message);

  final String message;
}
