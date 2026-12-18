import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';

/// 稍后再看列表控制器。
class WatchLaterController extends AsyncNotifier<List<WatchLaterItem>> {
  Future<List<WatchLaterItem>> _load() async {
    final auth = await ref.watch(authControllerProvider.future);
    if (auth is! AuthLoggedIn) return const [];
    return ref.read(userContentRepositoryProvider).getWatchLater();
  }

  @override
  Future<List<WatchLaterItem>> build() => _load();

  Future<bool> remove(int aid) async {
    final previous = state.value ?? const <WatchLaterItem>[];
    state = AsyncData(previous.where((item) => item.aid != aid).toList());
    try {
      await ref.read(userContentRepositoryProvider).removeWatchLater(aid);
      return true;
    } catch (_) {
      state = AsyncData(previous);
      return false;
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}

final watchLaterControllerProvider =
    AsyncNotifierProvider.autoDispose<WatchLaterController, List<WatchLaterItem>>(
      WatchLaterController.new,
    );
