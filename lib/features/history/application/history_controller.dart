import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/network/provider_retry.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';

/// Bilibili 历史记录页面状态。
class HistoryState {
  const HistoryState({
    this.items = const [],
    this.nextMax,
    this.nextViewAt,
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<BilibiliHistoryItem> items;
  final int? nextMax;
  final int? nextViewAt;
  final bool hasMore;
  final bool loadingMore;
  final String? loadMoreError;

  HistoryState copyWith({
    List<BilibiliHistoryItem>? items,
    int? nextMax,
    int? nextViewAt,
    bool? hasMore,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return HistoryState(
      items: items ?? this.items,
      nextMax: nextMax ?? this.nextMax,
      nextViewAt: nextViewAt ?? this.nextViewAt,
      hasMore: hasMore ?? this.hasMore,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
    );
  }
}

/// Bilibili 观看历史控制器（游标分页）。
class HistoryController extends AsyncNotifier<HistoryState> {
  Future<HistoryState> _load() async {
    final auth = await ref
        .watch(authControllerProvider.future)
        .timeout(const Duration(seconds: 10));
    if (auth is! AuthLoggedIn) return const HistoryState();
    final page = await ref
        .read(userContentRepositoryProvider)
        .getHistory()
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () => throw const BilibiliOfflineException(
            BilibiliOfflineException.timeoutMessage,
            isTimeout: true,
          ),
        );
    return HistoryState(
      items: List.unmodifiable(page.items),
      nextMax: page.nextMax,
      nextViewAt: page.nextViewAt,
      hasMore: page.hasMore,
    );
  }

  @override
  Future<HistoryState> build() => _load();

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(
      current.copyWith(loadingMore: true, clearLoadMoreError: true),
    );
    try {
      final page = await ref
          .read(userContentRepositoryProvider)
          .getHistory(
            cursorMax: current.nextMax,
            cursorViewAt: current.nextViewAt,
          );
      final seen = current.items
          .map((item) => '${item.bvid}|${item.aid}|${item.viewedAtSeconds}')
          .toSet();
      final merged = [
        ...current.items,
        ...page.items.where(
          (item) =>
              seen.add('${item.bvid}|${item.aid}|${item.viewedAtSeconds}'),
        ),
      ];
      state = AsyncData(
        current.copyWith(
          items: List.unmodifiable(merged),
          nextMax: page.nextMax ?? current.nextMax,
          nextViewAt: page.nextViewAt ?? current.nextViewAt,
          hasMore: page.hasMore,
          loadingMore: false,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(
          loadingMore: false,
          loadMoreError: error is BilibiliException
              ? error.message
              : errorMessageFor(error),
        ),
      );
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}

final historyControllerProvider =
    AsyncNotifierProvider.autoDispose<HistoryController, HistoryState>(
      HistoryController.new,
      retry: appProviderRetry,
    );
