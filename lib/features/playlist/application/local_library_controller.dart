import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences.dart';
import '../../../data/models/local_library.dart';
import '../../../data/repositories/local_library_repository.dart';

/// 本地曲库仓库 Provider。
final localLibraryRepositoryProvider = Provider<LocalLibraryRepository>(
  (ref) => LocalLibraryRepository(ref.watch(libraryStoreProvider)),
);

/// 本地曲库状态：最近播放。
///
/// Bilibili 收藏夹内容管理，离线音频由收藏夹缓存管理。
class LocalLibraryState {
  const LocalLibraryState({this.recent = const []});

  final List<RecentPlay> recent;

  LocalLibraryState copyWith({List<RecentPlay>? recent}) {
    return LocalLibraryState(recent: recent ?? this.recent);
  }
}

/// 本地曲库控制器：同步读取，异步持久化，状态变更立即反映到 UI。
class LocalLibraryController extends Notifier<LocalLibraryState> {
  LocalLibraryRepository get _repository =>
      ref.read(localLibraryRepositoryProvider);

  @override
  LocalLibraryState build() {
    final repository = ref.watch(localLibraryRepositoryProvider);
    return LocalLibraryState(recent: repository.loadRecent());
  }

  /// 记录最近播放，按曲目去重并置顶，最多保留 100 条。
  Future<void> recordRecent(StoredTrack track) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = <RecentPlay>[
      RecentPlay(track: track, playedAtMs: now),
      ...state.recent.where((item) => item.track.id != track.id),
    ];
    final capped = next.length > 100 ? next.sublist(0, 100) : next;
    state = state.copyWith(recent: List.unmodifiable(capped));
    await _repository.saveRecent(state.recent);
  }

  Future<void> clearRecent() async {
    state = state.copyWith(recent: const []);
    await _repository.saveRecent(const []);
  }
}

final localLibraryControllerProvider =
    NotifierProvider<LocalLibraryController, LocalLibraryState>(
      LocalLibraryController.new,
    );
