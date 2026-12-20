import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/local_library.dart';
import '../../../data/models/user_content.dart';
import '../../../data/models/video_detail.dart';
import '../../../data/models/video_detail_bundle.dart';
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

/// 解析出的详情与可播放队列项。
class PlaybackItemBundle {
  const PlaybackItemBundle({required this.detail, required this.item});

  final VideoDetail detail;
  final PlaybackItem item;
}

/// 曲库行为统一入口：解析视频、播放 / 入队、收藏、歌单与缓存。
class LibraryActions {
  LibraryActions(this._ref);

  final Ref _ref;

  StoredTrack? _cachedTrack({String? bvid, int? aid}) => _ref
      .read(cacheControllerProvider.notifier)
      .cachedTrackFor(bvid: bvid, aid: aid);

  StoredTrack? _cachedTrackForEntry({String? bvid, int? aid, int? page}) {
    if (page != null && page != 1) return null;
    return _cachedTrack(bvid: bvid, aid: aid);
  }

  /// 解析视频详情与可播放队列项（音频流在播放时由协调器按最佳音质解析）。
  Future<PlaybackItemBundle> _resolve({
    String? bvid,
    int? aid,
    int? page,
    int? favoriteFolderId,
  }) async {
    final detail = await _ref
        .read(videoRepositoryProvider)
        .getVideoDetail(
          bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
          aid: aid != null && aid > 0 ? aid : null,
        );
    final item = playbackItemFromDetail(
      detail,
      page: page,
      favoriteFolderId: favoriteFolderId,
    );
    return PlaybackItemBundle(detail: detail, item: item);
  }

  Future<ActionResult> _playItem(
    PlaybackItem item, {
    required String title,
  }) async {
    try {
      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playItem(item);
      final error = coordinator.state.errorMessage;
      if (coordinator.state.hasError && error != null) {
        return ActionResult.failure(error);
      }
      return ActionResult.success('正在播放 · $title');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> playEntry({
    String? bvid,
    int? aid,
    int? page,
    int? favoriteFolderId,
  }) async {
    final cached = _cachedTrackForEntry(bvid: bvid, aid: aid, page: page);
    if (cached != null) {
      return playStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
      );
    }
    try {
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        page: page,
        favoriteFolderId: favoriteFolderId,
      );
      return await _playItem(bundle.item, title: bundle.detail.title);
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 播放已加载的视频详情与最佳音质（视频详情页入口）。
  Future<ActionResult> playDetailBundle(
    VideoDetailBundle bundle, {
    int? page,
    int? favoriteFolderId,
  }) async {
    final detail = bundle.detail;
    final cached = _cachedTrackForEntry(
      bvid: detail.bvid,
      aid: detail.aid,
      page: page,
    );
    if (cached != null) {
      return playStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
      );
    }
    final item = PlaybackItem.fromVideoDetail(
      detail: detail,
      cid: bundle.selectedCid,
      favoriteFolderId: favoriteFolderId,
    );
    return _playItem(item, title: detail.title);
  }

  Future<ActionResult> enqueueEntry({
    String? bvid,
    int? aid,
    int? page,
    int? favoriteFolderId,
    bool playNext = false,
  }) async {
    final cached = _cachedTrackForEntry(bvid: bvid, aid: aid, page: page);
    if (cached != null) {
      return enqueueStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
        playNext: playNext,
      );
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
          .addToQueue(bundle.item, playNext: playNext);
      return ActionResult.success(
        added ? (playNext ? '已设为下一首播放' : '已加入队列') : '该视频已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 将已加载的视频详情加入队列或设为下一首（视频详情页入口）。
  Future<ActionResult> enqueueDetailBundle(
    VideoDetailBundle bundle, {
    int? page,
    int? favoriteFolderId,
    bool playNext = false,
  }) async {
    final detail = bundle.detail;
    final cached = _cachedTrackForEntry(
      bvid: detail.bvid,
      aid: detail.aid,
      page: page,
    );
    if (cached != null) {
      return enqueueStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
        playNext: playNext,
      );
    }
    try {
      final item = PlaybackItem.fromVideoDetail(
        detail: detail,
        cid: bundle.selectedCid,
        favoriteFolderId: favoriteFolderId,
      );
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(item, playNext: playNext);
      return ActionResult.success(
        added ? (playNext ? '已设为下一首播放' : '已加入队列') : '该视频已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  /// 本地已有缓存音频时的播放项（不触发网络请求）。
  PlaybackItem? _localFavoriteItem(
    FavoriteVideo video, {
    required int favoriteFolderId,
  }) {
    final cached = _cachedTrack(bvid: video.bvid, aid: video.aid);
    final localPath = cached?.localPath ?? video.audioPath;
    if (localPath == null ||
        localPath.isEmpty ||
        !File(localPath).existsSync()) {
      return null;
    }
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
    return PlaybackItem.fromStoredTrack(track, coverPath: video.coverPath);
  }

  /// 播放收藏夹中的视频：若本地已有缓存音频则直接离线播放，否则解析后播放并自动缓存。
  Future<ActionResult> playFavoriteVideo(
    FavoriteVideo video, {
    required int favoriteFolderId,
  }) async {
    final localItem = _localFavoriteItem(
      video,
      favoriteFolderId: favoriteFolderId,
    );
    if (localItem != null) {
      return _playItem(localItem, title: video.title);
    }
    return playEntry(
      bvid: video.bvid,
      aid: video.aid,
      favoriteFolderId: favoriteFolderId,
    );
  }

  /// 从收藏夹当前已加载列表播放：以该列表作为队列，并从 [startIndex] 开始。
  Future<ActionResult> playFavoriteVideos(
    List<FavoriteVideo> videos, {
    required int favoriteFolderId,
    int startIndex = 0,
  }) async {
    if (videos.isEmpty) {
      return const ActionResult.failure('收藏夹是空的');
    }
    try {
      final resolved = <({FavoriteVideo video, PlaybackItem item})>[];
      for (var i = 0; i < videos.length; i += 4) {
        final end = i + 4 > videos.length ? videos.length : i + 4;
        final batch = videos.sublist(i, end);
        final results = await Future.wait(
          batch.map((video) => _resolveFavoriteItem(video, favoriteFolderId)),
        );
        for (var j = 0; j < batch.length; j++) {
          final item = results[j];
          if (item != null) resolved.add((video: batch[j], item: item));
        }
      }
      if (resolved.isEmpty) {
        return const ActionResult.failure('收藏夹中没有可播放的视频');
      }
      final target = startIndex.clamp(0, videos.length - 1);
      final targetVideo = videos[target];
      var resolvedIndex = resolved.indexWhere(
        (entry) =>
            (targetVideo.bvid.isNotEmpty &&
                entry.video.bvid == targetVideo.bvid) ||
            (targetVideo.aid > 0 && entry.video.aid == targetVideo.aid),
      );
      if (resolvedIndex < 0) {
        return const ActionResult.failure('该视频暂时无法播放');
      }
      await _ref.read(playbackCoordinatorProvider).playQueue([
        for (final entry in resolved) entry.item,
      ], startIndex: resolvedIndex);
      return ActionResult.success('正在播放 · ${targetVideo.title}');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> playStoredTrack(StoredTrack track) =>
      _playItem(PlaybackItem.fromStoredTrack(track), title: track.title);

  Future<ActionResult> enqueueStoredTrack(
    StoredTrack track, {
    bool playNext = false,
  }) async {
    try {
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(PlaybackItem.fromStoredTrack(track), playNext: playNext);
      return ActionResult.success(
        added ? (playNext ? '已设为下一首播放' : '已加入队列') : '该曲目已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  }

  Future<ActionResult> playStoredTracks(
    List<StoredTrack> tracks, {
    int startIndex = 0,
  }) async {
    if (tracks.isEmpty) {
      return const ActionResult.failure('列表为空');
    }
    try {
      final items = [
        for (final track in tracks) PlaybackItem.fromStoredTrack(track),
      ];
      await _ref
          .read(playbackCoordinatorProvider)
          .playQueue(items, startIndex: startIndex.clamp(0, items.length - 1));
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
    String? startBvid,
    int? startAid,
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

      var startIndex = 0;
      final hasStart =
          (startBvid != null && startBvid.isNotEmpty) ||
          (startAid != null && startAid > 0);
      if (hasStart) {
        startIndex = items.indexWhere(
          (item) =>
              (startBvid != null &&
                  startBvid.isNotEmpty &&
                  item.bvid == startBvid) ||
              (startAid != null && startAid > 0 && item.aid == startAid),
        );
        if (startIndex < 0) {
          return const ActionResult.failure('该视频暂时无法播放');
        }
      }

      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playQueue(items, startIndex: startIndex);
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
    final localItem = _localFavoriteItem(
      video,
      favoriteFolderId: favoriteFolderId,
    );
    if (localItem != null) return localItem;
    try {
      final detail = await _ref
          .read(videoRepositoryProvider)
          .getVideoDetail(
            bvid: video.bvid.isNotEmpty ? video.bvid : null,
            aid: video.aid > 0 ? video.aid : null,
          );
      return playbackItemFromDetail(
        detail,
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
    if (favoriteFolderId == null) {
      return const ActionResult.failure('仅支持缓存收藏夹中的视频');
    }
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
      final detail = bundle.detail;
      final playUrl = await _ref
          .read(audioStreamRepositoryProvider)
          .resolve(
            bvid: detail.bvid,
            aid: detail.aid,
            cid: resolveCidForPage(detail, null),
          );
      final stream = playUrl.bestAudio;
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
