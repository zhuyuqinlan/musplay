import '../../../data/models/search_suggestion.dart';

/// 搜索候选词状态。
sealed class SearchSuggestionState {
  const SearchSuggestionState();
}

/// 无候选词（未输入 / 已清空 / 请求失败静默隐藏）。
final class SearchSuggestionIdle extends SearchSuggestionState {
  const SearchSuggestionIdle();
}

/// 正在获取候选词。
final class SearchSuggestionLoading extends SearchSuggestionState {
  const SearchSuggestionLoading();
}

/// 已获取候选词。
final class SearchSuggestionLoaded extends SearchSuggestionState {
  const SearchSuggestionLoaded({
    required this.keyword,
    required this.suggestions,
  });

  final String keyword;
  final List<SearchSuggestion> suggestions;
}
