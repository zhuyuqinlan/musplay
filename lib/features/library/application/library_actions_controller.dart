import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/local_library.dart';
import '../../../data/models/user_content.dart';
import '../../../data/models/video_detail.dart';
import '../../cache/application/cache_controller.dart';
import '../../player/application/player_providers.dart';
import '../../player/domain/playback_item.dart';
import 'library_actions.dart';

/// 曲库操作结果，用于页面统一的操作结果处理。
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

/// 曲库行为统一入口：解析视频、播放 / 入队、收藏、歌单与缓存。
class LibraryActions {
  LibraryActions(this._ref);

  final Ref _ref;

  StoredTrack? _cachedTrack({String? bvid, int? aid}) => _ref
      .read(cacheControllerProvider.notifier)
      .cachedTrackFor(bvid: bvid, aid: aid);

  Future<PlaybackItemBundle> _resolve({
    String? bvid,
    int? aid,
    int? page,
    int? favoriteFolderId,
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
      favoriteFolderId: favoriteFolderId,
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
    int? favoriteFolderId,
  }) async {
    if (page == null || page == 1) {
      final cached = _cachedTrack(bvid: bvid, aid: aid);
      if (cached != null) {
        return playStoredTrack(
          cached.copyWith(favoriteFolderId: favoriteFolderId),
        );
      }
    }
    try {
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        page: page,
        favoriteFolderId: favoriteFolderId,
      );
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
    int? favoriteFolderId,
  }) async {
    if (page == null || page == 1) {
      final cached = _cachedTrack(bvid: bvid, aid: aid);
      if (cached != null) {
        return enqueueStoredTrack(
          cached.copyWith(favoriteFolderId: favoriteFolderId),
        );
      }
    }
    try {
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        page: page,
        favoriteFolderId: favoriteFolderId,
      );
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(bundle.item);
      return ActionResult.success(added ? '已加入队列' : '该视频已在播放队列中');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 播放收藏夹中的视频：若本地已有缓存音频则直接离线播放，否则解析后播放并自动缓存。
  Future<ActionResult> playFavoriteVideo(
    FavoriteVideo video, {
    required int favoriteFolderId,
  }) async {
    final cached = _cachedTrack(bvid: video.bvid, aid: video.aid);
    final localPath = cached?.localPath ?? video.audioPath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      final track = cached != null
          ? cached.copyWith(
              localPath: localPath,
              favoriteFolderId: favoriteFolderId,
            )
          : StoredTrack(
              id: '${video.bvid.isEmpty ? 'av${video.aid}' : video.bvid}:0',
              title: video.title,
              author: video.author,
              coverUrl: video.coverUrl,
              bvid: video.bvid,
              aid: video.aid,
              cid: 0,
              durationMs: video.durationSeconds * 1000,
              localPath: localPath,
              favoriteFolderId: favoriteFolderId,
            );
      try {
        final coordinator = _ref.read(playbackCoordinatorProvider);
        await coordinator.playItem(
          PlaybackItem.fromStoredTrack(track, coverPath: video.coverPath),
        );
        final error = coordinator.state.errorMessage;
        if (coordinator.state.hasError && error != null) {
          return ActionResult.failure(error);
        }
        return ActionResult.success('正在播放 · ${video.title}');
      } catch (error) {
        return ActionResult.failure(errorMessageFor(error));
      }
    }
    return playEntry(
      bvid: video.bvid,
      aid: video.aid,
      favoriteFolderId: favoriteFolderId,
    );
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
      return ActionResult.success('正在播放 · ${tracks.length} 首');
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

  /// 用整个 Bilibili 收藏夹覆盖当前播放队列并开始播放。
  ///
  /// 会依次拉取收藏夹的全部分页，解析每个视频的详情后按原顺序替换队列；
  /// 无法解析的单个视频会被跳过，避免一个失效条目导致整个收藏夹无法播放。
  Future<ActionResult> playFavoriteFolder({
    required int mediaId,
    String? folderTitle,
  }) async {
    try {
      final videos = await _favoriteVideosForFolder(mediaId);
      if (videos.isEmpty) {
        return const ActionResult.failure('收藏夹是空的');
      }

      final items = <PlaybackItem>[];
      const batchSize = 4;
      for (var i = 0; i < videos.length; i += batchSize) {
        final end = i + batchSize > videos.length
            ? videos.length
            : i + batchSize;
        final batch = videos.sublist(i, end);
        final resolved = await Future.wait(
          batch.map((video) => _resolveFavoriteItem(video, mediaId)),
        );
        items.addAll(resolved.whereType<PlaybackItem>());
      }
      if (items.isEmpty) {
        return const ActionResult.failure('收藏夹中没有可播放的视频');
      }

      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playQueue(items);
      final error = coordinator.state.errorMessage;
      if (coordinator.state.hasError && error != null) {
        return ActionResult.failure(error);
      }
      return ActionResult.success(
        folderTitle == null || folderTitle.isEmpty
            ? '已覆盖播放队列 · ${items.length} 首'
            : '已用「$folderTitle」覆盖播放队列 · ${items.length} 首',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<List<FavoriteVideo>> _favoriteVideosForFolder(int mediaId) async {
    final repository = _ref.read(userContentRepositoryProvider);
    final videos = <FavoriteVideo>[];
    final seen = <String>{};
    try {
      var page = 1;
      var hasMore = true;
      while (hasMore) {
        final result = await repository.getFavoriteItems(mediaId, page: page);
        for (final video in result.items) {
          if (seen.add('${video.bvid}|${video.aid}')) videos.add(video);
        }
        hasMore = result.hasMore && result.items.isNotEmpty;
        page++;
      }
      return videos;
    } on BilibiliNetworkException {
      final cached = _ref
          .read(favoritesCacheRepositoryProvider)
          .load()
          ?.pages[mediaId];
      if (cached == null) rethrow;
      return List.unmodifiable(cached.items);
    }
  }

  Future<PlaybackItem?> _resolveFavoriteItem(
    FavoriteVideo video,
    int favoriteFolderId,
  ) async {
    final cached = _cachedTrack(bvid: video.bvid, aid: video.aid);
    if (cached != null) {
      return PlaybackItem.fromStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
        coverPath: video.coverPath,
      );
    }
    final localPath = video.audioPath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      final track = StoredTrack(
        id: '${video.bvid.isEmpty ? 'av${video.aid}' : video.bvid}:0',
        title: video.title,
        author: video.author,
        coverUrl: video.coverUrl,
        bvid: video.bvid,
        aid: video.aid,
        cid: 0,
        durationMs: video.durationSeconds * 1000,
        localPath: localPath,
        favoriteFolderId: favoriteFolderId,
      );
      return PlaybackItem.fromStoredTrack(track, coverPath: video.coverPath);
    }
    try {
      final detail = await _ref
          .read(videoRepositoryProvider)
          .getVideoDetail(
            bvid: video.bvid.isNotEmpty ? video.bvid : null,
            aid: video.aid > 0 ? video.aid : null,
          );
      return PlaybackItem.fromVideoDetail(
        detail: detail,
        selectedStream: null,
        favoriteFolderId: favoriteFolderId,
        coverPath: video.coverPath,
      );
    } catch (_) {
      return null;
    }
  }

  /// 把视频条目解析为最近播放 / 本地快照（不播放）。
  Future<StoredTrack> resolveTrack({String? bvid, int? aid, int? page}) async {
    final detail = await _ref
        .read(videoRepositoryProvider)
        .getVideoDetail(
          bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
          aid: aid != null && aid > 0 ? aid : null,
        );
    return playbackItemFromDetail(detail, page: page).toStoredTrack();
  }

  Future<ActionResult> addEntryToFavorites({
    required int aid,
    required int mediaId,
    String? folderTitle,
  }) async {
    try {
      await _ref
          .read(userContentRepositoryProvider)
          .addFavorite(aid: aid, mediaIds: [mediaId]);
      return ActionResult.success(
        folderTitle == null || folderTitle.isEmpty
            ? '已加入收藏夹'
            : '已加入收藏夹「$folderTitle」',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 缓存指定视频的默认最佳音质，完成后可在收藏夹断网播放。
  Future<ActionResult> cacheEntry({
    String? bvid,
    int? aid,
    int? favoriteFolderId,
  }) async {
    try {
      final cached = _cachedTrack(bvid: bvid, aid: aid);
      if (cached != null) {
        return const ActionResult.success('该曲目已缓存，可离线播放');
      }
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        favoriteFolderId: favoriteFolderId,
      );
      final stream = bundle.stream;
      if (stream == null) {
        return const ActionResult.failure('没有可缓存的音频流');
      }
      final added = await _ref
          .read(cacheControllerProvider.notifier)
          .enqueue(bundle.item, stream);
      return ActionResult.success(
        added ? '已开始缓存 · ${stream.qualityLabel}' : '该曲目已在缓存队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> cacheFavoriteVideo(
    FavoriteVideo video, {
    int? favoriteFolderId,
  }) => cacheEntry(
    bvid: video.bvid,
    aid: video.aid,
    favoriteFolderId: favoriteFolderId,
  );
}

final libraryActionsProvider = Provider<LibraryActions>(
  (ref) => LibraryActions(ref),
);
