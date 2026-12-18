import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/video_search_result.dart';
import 'search_state.dart';

/// 视频搜索控制器，支持分页加载。
class SearchController extends Notifier<SearchState> {
  String _keyword = '';
  int _page = 1;
  int _generation = 0;

  @override
  SearchState build() => const SearchIdle();

  Future<void> search(String input) async {
    final keyword = input.trim();
    if (keyword.isEmpty) return;
    _keyword = keyword;
    _page = 1;
    final generation = ++_generation;
    state = const SearchLoading();
    try {
      final result = await ref
          .read(videoRepositoryProvider)
          .searchVideos(keyword, page: 1);
      if (generation != _generation) return;
      state = SearchLoaded(keyword: keyword, result: result);
    } catch (error) {
      if (generation != _generation) return;
      state = SearchError(errorMessageFor(error));
    }
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! SearchLoaded ||
        !current.result.hasMore ||
        current.loadingMore) {
      return;
    }
    final generation = _generation;
    state = SearchLoaded(
      keyword: current.keyword,
      result: current.result,
      loadingMore: true,
    );
    try {
      final next = await ref
          .read(videoRepositoryProvider)
          .searchVideos(_keyword, page: _page + 1);
      if (generation != _generation) return;
      _page += 1;
      final seen = current.result.items.map((item) => item.bvid).toSet();
      final merged = [
        ...current.result.items,
        ...next.items.where((item) => seen.add(item.bvid)),
      ];
      state = SearchLoaded(
        keyword: current.keyword,
        result: VideoSearchResult(
          items: List.unmodifiable(merged),
          page: next.page,
          pageSize: next.pageSize,
          total: next.total,
          numPages: next.numPages,
        ),
      );
    } catch (error) {
      if (generation != _generation) return;
      state = SearchLoaded(
        keyword: current.keyword,
        result: current.result,
        errorMessage: errorMessageFor(error),
      );
    }
  }

  Future<void> retry() async {
    if (_keyword.isEmpty) return;
    await search(_keyword);
  }

  void reset() {
    _generation++;
    _keyword = '';
    _page = 1;
    state = const SearchIdle();
  }
}

final searchControllerProvider =
    NotifierProvider.autoDispose<SearchController, SearchState>(
      SearchController.new,
    );
