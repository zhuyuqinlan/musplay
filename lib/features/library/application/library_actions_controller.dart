import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/local_library.dart';
import '../../../data/models/video_detail.dart';
import '../../download/application/download_controller.dart';
import '../../player/application/player_providers.dart';
import '../../player/domain/playback_item.dart';
import '../../playlist/application/local_library_controller.dart';
import 'library_actions.dart';

/// 曲库操作结果，用于页面统一的 SnackBar 反馈。
class ActionResult {
  const ActionResult.success(this.message) : isError = false;
  const ActionResult.failure(this.message) : isError = true;

  final String message;
  final bool isError;
}

/// 解析出的详情、可播放队列项与音频流。
class PlaybackItemBundle {
  const PlaybackItemBundle({
    required this.detail,
    required this.item,
    required this.stream,
  });

  final VideoDetail detail;
  final PlaybackItem item;
  final AudioStream? stream;
}

/// 曲库行为统一入口：解析视频、播放 / 入队、收藏、歌单、稍后再看与下载。
class LibraryActions {
  LibraryActions(this._ref);

  final Ref _ref;

  Future<PlaybackItemBundle> _resolve({
    String? bvid,
    int? aid,
    int? page,
  }) async {
    final videoRepository = _ref.read(videoRepositoryProvider);
    final audioStreams = _ref.read(audioStreamRepositoryProvider);
    final detail = await videoRepository.getVideoDetail(
      bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
      aid: aid != null && aid > 0 ? aid : null,
    );
    final cid = resolveCidForPage(detail, page);
    final playUrl = await audioStreams.resolve(
      bvid: detail.bvid,
      aid: detail.aid,
      cid: cid,
    );
    final item = playbackItemFromDetail(
      detail,
      stream: playUrl.bestAudio,
      page: page,
    );
    return PlaybackItemBundle(
      detail: detail,
      item: item,
      stream: playUrl.bestAudio,
    );
  }

  Future<ActionResult> playEntry({
    String? bvid,
    int? aid,
    int? page,
  }) async {
    try {
      final bundle = await _resolve(bvid: bvid, aid: aid, page: page);
      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playItem(bundle.item);
      final error = coordinator.state.errorMessage;
      if (coordinator.state.hasError && error != null) {
        return ActionResult.failure(error);
      }
      return ActionResult.success('正在播放 · ${bundle.detail.title}');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> enqueueEntry({
    String? bvid,
    int? aid,
    int? page,
  }) async {
    try {
      final bundle = await _resolve(bvid: bvid, aid: aid, page: page);
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(bundle.item);
      return ActionResult.success(added ? '已加入队列' : '该视频已在播放队列中');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> playStoredTrack(StoredTrack track) async {
    try {
      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playItem(PlaybackItem.fromStoredTrack(track));
      final error = coordinator.state.errorMessage;
      if (coordinator.state.hasError && error != null) {
        return ActionResult.failure(error);
      }
      return ActionResult.success('正在播放 · ${track.title}');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> enqueueStoredTrack(StoredTrack track) async {
    try {
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(PlaybackItem.fromStoredTrack(track));
      return ActionResult.success(added ? '已加入队列' : '该曲目已在播放队列中');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> playStoredTracks(List<StoredTrack> tracks) async {
    if (tracks.isEmpty) {
      return const ActionResult.failure('列表为空');
    }
    try {
      final items = [
        for (final track in tracks) PlaybackItem.fromStoredTrack(track),
      ];
      await _ref.read(playbackCoordinatorProvider).playQueue(items);
      return ActionResult.success('正在播放歌单 · ${tracks.length} 首');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> enqueueStoredTracks(List<StoredTrack> tracks) async {
    if (tracks.isEmpty) {
      return const ActionResult.failure('列表为空');
    }
    final coordinator = _ref.read(playbackCoordinatorProvider);
    var addedCount = 0;
    try {
      for (final track in tracks) {
        final added = await coordinator.addToQueue(
          PlaybackItem.fromStoredTrack(track),
        );
        if (added) addedCount++;
      }
      return ActionResult.success(
        addedCount > 0 ? '已加入 $addedCount 首曲目到队列' : '这些曲目已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 把视频条目解析为本地快照（不播放），用于收藏、歌单与稍后再看。
  Future<StoredTrack> resolveTrack({
    String? bvid,
    int? aid,
    int? page,
  }) async {
    final detail = await _ref
        .read(videoRepositoryProvider)
        .getVideoDetail(
          bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
          aid: aid != null && aid > 0 ? aid : null,
        );
    return playbackItemFromDetail(detail, page: page).toStoredTrack();
  }

  Future<ActionResult> toggleFavoriteTrack(StoredTrack track) async {
    final added = await _ref
        .read(localLibraryControllerProvider.notifier)
        .toggleFavorite(track);
    return ActionResult.success(added ? '已收藏到本地' : '已取消本地收藏');
  }

  Future<ActionResult> toggleFavoriteEntry({
    String? bvid,
    int? aid,
    int? page,
  }) async {
    try {
      final track = await resolveTrack(bvid: bvid, aid: aid, page: page);
      return await toggleFavoriteTrack(track);
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> addEntryToPlaylist(
    String playlistId, {
    required StoredTrack track,
    required String playlistName,
  }) async {
    final added = await _ref
        .read(localLibraryControllerProvider.notifier)
        .addToPlaylist(playlistId, track);
    return ActionResult.success(
      added ? '已添加到「$playlistName」' : '该曲目已在「$playlistName」中',
    );
  }

  Future<ActionResult> addEntryToWatchLater({required int aid}) async {
    try {
      await _ref.read(userContentRepositoryProvider).addWatchLater(aid);
      return const ActionResult.success('已加入稍后再看');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> enqueueDownload(
    PlaybackItem item,
    AudioStream stream,
  ) async {
    try {
      final added = await _ref
          .read(downloadControllerProvider.notifier)
          .enqueue(item, stream);
      return ActionResult.success(
        added ? '已开始下载 · ${stream.qualityLabel}' : '该音质已存在下载任务',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }
}

final libraryActionsProvider = Provider<LibraryActions>(
  (ref) => LibraryActions(ref),
);
