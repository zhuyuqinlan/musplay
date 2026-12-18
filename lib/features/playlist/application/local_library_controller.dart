import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences.dart';
import '../../../data/models/local_library.dart';
import '../../../data/repositories/local_library_repository.dart';

/// 本地曲库仓库 Provider。
final localLibraryRepositoryProvider = Provider<LocalLibraryRepository>(
  (ref) => LocalLibraryRepository(ref.watch(libraryStoreProvider)),
);

/// 本地曲库状态：最近播放与本地音乐（下载 / 导入）。
///
/// Bilibili 收藏夹即歌单。
class LocalLibraryState {
  const LocalLibraryState({
    this.recent = const [],
    this.localTracks = const [],
  });

  final List<RecentPlay> recent;
  final List<StoredTrack> localTracks;

  LocalLibraryState copyWith({
    List<RecentPlay>? recent,
    List<StoredTrack>? localTracks,
  }) {
    return LocalLibraryState(
      recent: recent ?? this.recent,
      localTracks: localTracks ?? this.localTracks,
    );
  }
}

/// 本地曲库控制器：同步读取，异步持久化，状态变更立即反映到 UI。
class LocalLibraryController extends Notifier<LocalLibraryState> {
  LocalLibraryRepository get _repository =>
      ref.read(localLibraryRepositoryProvider);

  @override
  LocalLibraryState build() {
    final repository = ref.watch(localLibraryRepositoryProvider);
    return LocalLibraryState(
      recent: repository.loadRecent(),
      localTracks: repository.loadLocalTracks(),
    );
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

  /// 添加本地音频（下载完成或手动导入），按本地路径去重。
  Future<void> addLocalTrack(StoredTrack track) async {
    final path = track.localPath;
    if (path == null || path.isEmpty) return;
    final existingIndex = state.localTracks.indexWhere(
      (item) => item.localPath == path || item.id == track.id,
    );
    final next = [...state.localTracks];
    if (existingIndex >= 0) {
      next[existingIndex] = track;
    } else {
      next.insert(0, track);
    }
    state = state.copyWith(localTracks: List.unmodifiable(next));
    await _repository.saveLocalTracks(state.localTracks);
  }

  Future<void> addLocalTracks(Iterable<StoredTrack> tracks) async {
    for (final track in tracks) {
      await addLocalTrack(track);
    }
  }

  Future<void> removeLocalTrack(String id) async {
    final next = state.localTracks
        .where((track) => track.id != id)
        .toList(growable: false);
    state = state.copyWith(localTracks: next);
    await _repository.saveLocalTracks(next);
  }
}

final localLibraryControllerProvider =
    NotifierProvider<LocalLibraryController, LocalLibraryState>(
      LocalLibraryController.new,
    );
