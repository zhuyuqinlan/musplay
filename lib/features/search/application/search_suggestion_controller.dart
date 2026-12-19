import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/data_providers.dart';
import 'search_suggestion_state.dart';

/// 搜索候选词控制器：输入防抖、丢弃过期响应、失败静默隐藏。
class SearchSuggestionController extends Notifier<SearchSuggestionState> {
  static const Duration _debounceDuration = Duration(milliseconds: 250);

  Timer? _debounce;
  int _generation = 0;
  bool _disposed = false;

  @override
  SearchSuggestionState build() {
    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
    });
    return const SearchSuggestionIdle();
  }

  /// 输入变化时调用；空文本立即清空并取消防抖。
  void updateQuery(String input) {
    _debounce?.cancel();
    final keyword = input.trim();
    final generation = ++_generation;
    if (keyword.isEmpty) {
      state = const SearchSuggestionIdle();
      return;
    }
    _debounce = Timer(_debounceDuration, () => _fetch(keyword, generation));
  }

  Future<void> _fetch(String keyword, int generation) async {
    if (_disposed || generation != _generation) return;
    final current = state;
    if (current is! SearchSuggestionLoaded || current.keyword != keyword) {
      state = const SearchSuggestionLoading();
    }
    try {
      final suggestions = await ref
          .read(videoRepositoryProvider)
          .searchSuggestions(keyword);
      if (_disposed || generation != _generation) return;
      state = SearchSuggestionLoaded(
        keyword: keyword,
        suggestions: suggestions,
      );
    } catch (_) {
      if (_disposed || generation != _generation) return;
      state = const SearchSuggestionIdle();
    }
  }

  /// 提交搜索 / 清空输入时取消待执行请求并重置状态。
  void clear() {
    _debounce?.cancel();
    _generation++;
    state = const SearchSuggestionIdle();
  }
}

final searchSuggestionControllerProvider =
    NotifierProvider.autoDispose<
      SearchSuggestionController,
      SearchSuggestionState
    >(SearchSuggestionController.new);
