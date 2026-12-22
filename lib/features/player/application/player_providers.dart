import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/repositories/audio_stream_repository.dart';
import '../../cache/application/cache_controller.dart';
import '../../playlist/application/local_library_controller.dart';
import '../domain/playback_item.dart';
import '../domain/player_state.dart';
import '../infrastructure/just_audio_engine.dart';
import '../infrastructure/shared_preferences_queue_store.dart';
import 'playback_coordinator.dart';
import '../../../core/storage/preferences.dart';

/// 桌面播放引擎初始化失败时的提示信息；由 main() 在初始化失败时覆盖。
final engineInitErrorProvider = Provider<String?>((ref) => null);

String? _existingLocalAudio(String? path) {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  return file.existsSync() && file.lengthSync() > 0 ? path : null;
}

/// 根据队列项解析音频流：优先使用本地缓存音频，其次按最佳音质请求播放地址。
///
/// - [localPathResolver]：队列项未携带 `localPath` 时查找已缓存音频文件；
/// - [detailResolver]：队列项来自收藏夹元数据且 `cid <= 0` 时补全详情 cid。
Future<AudioStream?> resolvePlaybackStream(
  AudioStreamRepository repository,
  PlaybackItem item, {
  bool forceRefresh = false,
  Future<String?> Function(PlaybackItem item)? localPathResolver,
  Future<PlaybackItem?> Function(PlaybackItem item)? detailResolver,
}) async {
  var localPath = _existingLocalAudio(item.localPath);
  if (localPath == null && localPathResolver != null) {
    localPath = _existingLocalAudio(await localPathResolver(item));
  }
  if (localPath != null) {
    return AudioStream.local(localPath);
  }
  var target = item;
  if (target.cid <= 0 && detailResolver != null) {
    final resolved = await detailResolver(target);
    if (resolved == null) return null;
    target = resolved;
  }
  final result = await repository.resolve(
    bvid: target.bvid.isEmpty ? null : target.bvid,
    aid: target.aid > 0 ? target.aid : null,
    cid: target.cid,
    forceRefresh: forceRefresh,
  );
  return result.bestAudio;
}

/// 全局播放协调器；测试中可覆盖为使用 FakeAudioEngine 的实例。
final playbackCoordinatorProvider = Provider<PlaybackCoordinator>((ref) {
  final repository = ref.watch(audioStreamRepositoryProvider);
  final preferences = ref.watch(sharedPreferencesProvider);
  final coordinator = PlaybackCoordinator(
    engine: JustAudioEngine(),
    // 不记录 / 恢复播放进度，每次播放从头开始。
    queueStore: SharedPreferencesPlaybackQueueStore(preferences),
    resolveStream: (item, {forceRefresh = false}) => resolvePlaybackStream(
      repository,
      item,
      forceRefresh: forceRefresh,
      localPathResolver: (target) async {
        final cached = ref
            .read(cacheControllerProvider.notifier)
            .cachedTrackFor(
              bvid: target.bvid,
              aid: target.aid,
              cid: target.cid,
            );
        final fromTask = _existingLocalAudio(cached?.localPath);
        if (fromTask != null) return fromTask;
        return ref
            .read(favoritesCacheRepositoryProvider)
            .audioPathFor(bvid: target.bvid, aid: target.aid, cid: target.cid);
      },
      detailResolver: (target) async {
        final detail = await ref
            .read(videoRepositoryProvider)
            .getVideoDetail(
              bvid: target.bvid.isEmpty ? null : target.bvid,
              aid: target.aid > 0 ? target.aid : null,
            );
        if (detail.cid <= 0) return null;
        final pages = detail.pages;
        final multiPage = pages.length > 1;
        final matched = multiPage
            ? pages.where((p) => p.cid == detail.cid).firstOrNull
            : null;
        return target.withResolvedCid(
          detail.cid,
          pageInfo: matched,
          pageCount: multiPage ? pages.length : null,
        );
      },
    ),
    engineInitError: ref.watch(engineInitErrorProvider),
    onTrackStarted: (item) {
      unawaited(
        ref
            .read(localLibraryControllerProvider.notifier)
            .recordRecent(item.toStoredTrack()),
      );
      unawaited(
        ref.read(cacheControllerProvider.notifier).autoCachePlayed(item),
      );
    },
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

/// 播放器 UI 状态流：先发出当前快照，再转发后续变化。
final playerStateProvider = StreamProvider<PlayerState>((ref) {
  final coordinator = ref.watch(playbackCoordinatorProvider);
  late StreamController<PlayerState> controller;
  StreamSubscription<PlayerState>? subscription;
  controller = StreamController<PlayerState>(
    onListen: () {
      controller.add(coordinator.state);
      subscription = coordinator.stateStream.listen(controller.add);
    },
    onCancel: () => subscription?.cancel(),
  );
  ref.onDispose(() {
    subscription?.cancel();
    controller.close();
  });
  return controller.stream;
});
