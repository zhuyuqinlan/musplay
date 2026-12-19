import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/repositories/audio_stream_repository.dart';
import '../../cache/application/cache_controller.dart';
import '../../playlist/application/local_library_controller.dart';
import '../domain/playback_item.dart';
import '../domain/player_state.dart';
import '../infrastructure/just_audio_engine.dart';
import '../infrastructure/shared_preferences_position_store.dart';
import '../infrastructure/shared_preferences_queue_store.dart';
import 'playback_coordinator.dart';
import '../../../core/storage/preferences.dart';

/// 桌面播放引擎初始化失败时的提示信息；由 main() 在初始化失败时覆盖。
final engineInitErrorProvider = Provider<String?>((ref) => null);

/// 根据队列项解析音频流（优先用户选择的音质，否则取最高可用音质）。
Future<AudioStream?> resolvePlaybackStream(
  AudioStreamRepository repository,
  PlaybackItem item, {
  bool forceRefresh = false,
}) async {
  if (item.isLocal) {
    return AudioStream.local(item.localPath!);
  }
  final result = await repository.resolve(
    bvid: item.bvid.isEmpty ? null : item.bvid,
    aid: item.aid > 0 ? item.aid : null,
    cid: item.cid,
    forceRefresh: forceRefresh,
  );
  if (result.audioStreams.isEmpty) return null;
  final preferredId = item.preferredStreamId;
  if (preferredId != null) {
    for (final stream in result.audioStreams) {
      if (stream.id == preferredId && stream.source == item.preferredSource) {
        return stream;
      }
    }
    for (final stream in result.audioStreams) {
      if (stream.id == preferredId) return stream;
    }
  }
  return result.bestAudio;
}

/// 当前曲目可选音质列表查询参数。
typedef PlaybackStreamsQuery = ({String bvid, int aid, int cid});

/// 根据当前曲目获取全部可用音频流（供播放页音质下拉框使用）。
///
/// 与播放解析共用 [AudioStreamRepository] 缓存，通常不会产生额外请求。
final playbackStreamsProvider = FutureProvider.autoDispose
    .family<List<AudioStream>, PlaybackStreamsQuery>((ref, query) async {
      final repository = ref.watch(audioStreamRepositoryProvider);
      final result = await repository.resolve(
        bvid: query.bvid.isEmpty ? null : query.bvid,
        aid: query.aid > 0 ? query.aid : null,
        cid: query.cid,
      );
      return result.audioStreams;
    });

/// 全局播放协调器；测试中可覆盖为使用 FakeAudioEngine 的实例。
final playbackCoordinatorProvider = Provider<PlaybackCoordinator>((ref) {
  final repository = ref.watch(audioStreamRepositoryProvider);
  final preferences = ref.watch(sharedPreferencesProvider);
  final coordinator = PlaybackCoordinator(
    engine: JustAudioEngine(),
    resolveStream: (item, {forceRefresh = false}) =>
        resolvePlaybackStream(repository, item, forceRefresh: forceRefresh),
    positionStore: SharedPreferencesPlaybackPositionStore(preferences),
    queueStore: SharedPreferencesPlaybackQueueStore(preferences),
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
