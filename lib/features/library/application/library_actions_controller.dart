import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/network_toast.dart';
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

/// 曲库行为统一入口：解析视频、播放 / 入队、收藏与缓存。
class LibraryActions {
  LibraryActions(this._ref);

  final Ref _ref;

  /// 单视频详情解析超时时间（与 HTTP 10 秒超时一致）。
  static const Duration detailResolveTimeout = Duration(seconds: 10);

  /// 多视频列表展开（点击列表项 / 播放全部）整体超时时间。
  static const Duration listExpandTimeout = Duration(seconds: 15);

  /// 统一包装操作结果：失败时弹出可读提示（节流防刷屏），调用方无需各自处理。
  ActionResult _result(ActionResult result) {
    if (result.isError) reportActionMessage(result.message);
    return result;
  }

  Future<ActionResult> _runAction(Future<ActionResult> Function() body) async {
    try {
      return _result(await body());
    } on BilibiliOfflineException catch (error) {
      reportNetworkOffline(error);
      return ActionResult.failure(error.message);
    } catch (error) {
      return _result(ActionResult.failure(errorMessageFor(error)));
    }
  }

  StoredTrack? _cachedTrack({String? bvid, int? aid, int? cid}) => _ref
      .read(cacheControllerProvider.notifier)
      .cachedTrackFor(bvid: bvid, aid: aid, cid: cid);

  StoredTrack? _cachedTrackForEntry({
    String? bvid,
    int? aid,
    int? page,
    int? cid,
  }) {
    if (page != null && page != 1) return null;
    return _cachedTrack(bvid: bvid, aid: aid, cid: cid);
  }

  /// 解析视频详情与可播放队列项（音频流在播放时由协调器按最佳音质解析）。
  ///
  /// [cid] 为已知的目标分 P cid（如历史记录），优先于 [page]。
  Future<PlaybackItemBundle> _resolve({
    String? bvid,
    int? aid,
    int? page,
    int? cid,
    int? favoriteFolderId,
  }) async {
    final detail = await _ref
        .read(videoRepositoryProvider)
        .getVideoDetail(
          bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
          aid: aid != null && aid > 0 ? aid : null,
        )
        .timeout(
          detailResolveTimeout,
          onTimeout: () => throw const BilibiliOfflineException(
            BilibiliOfflineException.timeoutMessage,
            isTimeout: true,
          ),
        );
    final item = playbackItemFromDetail(
      detail,
      page: page ?? resolvePageForCid(detail, cid),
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
      if (coordinator.lastPlaybackRolledBack) {
        // 失败提示已由协调器弹出，此处返回静默成功避免二次弹窗。
        return const ActionResult.success('');
      }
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
    int? cid,
    int? favoriteFolderId,
  }) => _runAction(() async {
    try {
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        page: page,
        cid: cid,
        favoriteFolderId: favoriteFolderId,
      );
      // 多 P 视频整组入队（文件夹），从目标分 P 开始播放。
      final items = _detailQueueItems(
        bundle.detail,
        favoriteFolderId: favoriteFolderId,
      );
      if (items.length > 1) {
        final startCid = bundle.item.cid;
        var startIndex = items.indexWhere((item) => item.cid == startCid);
        if (startIndex < 0) startIndex = 0;
        final coordinator = _ref.read(playbackCoordinatorProvider);
        await coordinator.playQueue(items, startIndex: startIndex);
        if (coordinator.lastPlaybackRolledBack) {
          return const ActionResult.success('已切回正在播放的歌曲');
        }
        if (coordinator.state.hasError &&
            coordinator.state.errorMessage != null) {
          return ActionResult.failure(coordinator.state.errorMessage!);
        }
        return ActionResult.success('正在播放 · ${bundle.detail.title}');
      }
      final cached = _cachedTrackForEntry(bvid: bvid, aid: aid, page: page);
      if (cached != null) {
        return await playStoredTrack(
          cached.copyWith(favoriteFolderId: favoriteFolderId),
        );
      }
      return await _playItem(bundle.item, title: bundle.detail.title);
    } catch (error) {
      // 断网等解析失败时回退本地缓存离线播放。
      if (error is BilibiliOfflineException) {
        final local = _cachedLocalForVideo(bvid: bvid, aid: aid, cid: cid);
        if (local != null) {
          return playStoredTrack(
            local.copyWith(favoriteFolderId: favoriteFolderId),
          );
        }
      }
      final fallbackCid = cid;
      final localItem = _cachedTrackForEntry(
        bvid: bvid,
        aid: aid,
        page: page,
        cid: fallbackCid,
      );
      if (localItem != null) {
        return playStoredTrack(
          localItem.copyWith(favoriteFolderId: favoriteFolderId),
        );
      }
      return ActionResult.failure(errorMessageFor(error));
    }
  });

  /// 播放已加载的视频详情与最佳音质（视频详情页入口）。
  ///
  /// 多 P 视频会把全部分 P 一并加入播放队列（当成文件夹），从选中的分 P 开始。
  Future<ActionResult> playDetailBundle(
    VideoDetailBundle bundle, {
    int? page,
    int? favoriteFolderId,
  }) => _runAction(() async {
    final detail = bundle.detail;
    final cached = _cachedTrackForEntry(
      bvid: detail.bvid,
      aid: detail.aid,
      page: page,
    );
    if (cached != null &&
        (page == null || page == 1) &&
        detail.pages.length <= 1) {
      return playStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
      );
    }
    final items = _detailQueueItems(detail, favoriteFolderId: favoriteFolderId);
    var startIndex = items.indexWhere((item) => item.cid == bundle.selectedCid);
    if (startIndex < 0) startIndex = 0;
    final coordinator = _ref.read(playbackCoordinatorProvider);
    await coordinator.playQueue(items, startIndex: startIndex);
    if (coordinator.lastPlaybackRolledBack) {
      return const ActionResult.success('已切回正在播放的歌曲');
    }
    final error = coordinator.state.errorMessage;
    if (coordinator.state.hasError && error != null) {
      return ActionResult.failure(error);
    }
    return ActionResult.success('正在播放 · ${detail.title}');
  });

  /// 构造详情视频的完整队列项：多 P 视频展开为全部分 P。
  List<PlaybackItem> _detailQueueItems(
    VideoDetail detail, {
    int? favoriteFolderId,
  }) {
    if (detail.pages.length > 1) {
      return [
        for (final pageInfo in detail.pages)
          PlaybackItem.fromVideoDetail(
            detail: detail,
            cid: pageInfo.cid,
            favoriteFolderId: favoriteFolderId,
            pageInfo: pageInfo,
          ),
      ];
    }
    return [
      PlaybackItem.fromVideoDetail(
        detail: detail,
        cid: detail.cid,
        favoriteFolderId: favoriteFolderId,
      ),
    ];
  }

  Future<ActionResult> enqueueEntry({
    String? bvid,
    int? aid,
    int? page,
    int? cid,
    int? favoriteFolderId,
    bool playNext = false,
  }) => _runAction(() async {
    try {
      // 先解析详情以判断分 P 数：多 P 视频整组入队（含已缓存的分 P）。
      final bundle = await _resolve(
        bvid: bvid,
        aid: aid,
        page: page,
        cid: cid,
        favoriteFolderId: favoriteFolderId,
      );
      final detail = bundle.detail;
      if (detail.pages.length > 1) {
        final items = _detailQueueItems(
          detail,
          favoriteFolderId: favoriteFolderId,
        );
        final startCid = bundle.item.cid;
        var startIndex = items.indexWhere((item) => item.cid == startCid);
        if (startIndex < 0) startIndex = 0;
        final added = await _ref
            .read(playbackCoordinatorProvider)
            .addQueueItems(items, playNext: playNext, startIndex: startIndex);
        return ActionResult.success(
          added
              ? (playNext
                    ? '已设为下一首播放 · ${items.length} 个分 P'
                    : '已加入队列 · ${items.length} 个分 P')
              : '该视频已在播放队列中',
        );
      }
      final cached = _cachedTrackForEntry(bvid: bvid, aid: aid, page: page);
      if (cached != null) {
        return await enqueueStoredTrack(
          cached.copyWith(favoriteFolderId: favoriteFolderId),
          playNext: playNext,
        );
      }
      final added = await _ref
          .read(playbackCoordinatorProvider)
          .addToQueue(bundle.item, playNext: playNext);
      return ActionResult.success(
        added ? (playNext ? '已设为下一首播放' : '已加入队列') : '该视频已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  });

  /// 将已加载的视频详情加入队列或设为下一首（视频详情页入口）。
  ///
  /// 多 P 视频会把全部分 P 一并加入队列（当成文件夹）。
  Future<ActionResult> enqueueDetailBundle(
    VideoDetailBundle bundle, {
    int? page,
    int? favoriteFolderId,
    bool playNext = false,
  }) => _runAction(() async {
    final detail = bundle.detail;
    final cached = _cachedTrackForEntry(
      bvid: detail.bvid,
      aid: detail.aid,
      page: page,
    );
    if (cached != null &&
        (page == null || page == 1) &&
        detail.pages.length <= 1) {
      return enqueueStoredTrack(
        cached.copyWith(favoriteFolderId: favoriteFolderId),
        playNext: playNext,
      );
    }
    try {
      final coordinator = _ref.read(playbackCoordinatorProvider);
      final items = _detailQueueItems(
        detail,
        favoriteFolderId: favoriteFolderId,
      );
      if (detail.pages.length > 1) {
        // 多 P：整组按文件夹加入，保持分 P 顺序（playNext 时整组插到当前曲目后），
        // 从选中的分 P 开始播。
        final selected = items.indexWhere(
          (item) => item.cid == bundle.selectedCid,
        );
        final added = await coordinator.addQueueItems(
          items,
          playNext: playNext,
          startIndex: selected < 0 ? 0 : selected,
        );
        return ActionResult.success(
          added
              ? (playNext
                    ? '已设为下一首播放 · ${detail.pages.length} 个分 P'
                    : '已加入队列 · ${detail.pages.length} 个分 P')
              : '该视频已在播放队列中',
        );
      }
      final added = await coordinator.addToQueue(
        items.single,
        playNext: playNext,
      );
      return ActionResult.success(
        added ? (playNext ? '已设为下一首播放' : '已加入队列') : '该视频已在播放队列中',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  });

  String? _existingLocalAudio(String? path) {
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0 ? path : null;
  }

  /// 查找某视频本地已缓存的音频（优先匹配指定 [cid]，未指定或指定分 P 未缓存时
  /// 回退到任意已缓存分 P；不发起网络请求）。
  StoredTrack? _cachedLocalForVideo({String? bvid, int? aid, int? cid}) {
    final cache = _ref.read(cacheControllerProvider.notifier);
    if (cid != null && cid > 0) {
      return cache.cachedTrackFor(bvid: bvid, aid: aid, cid: cid);
    }
    // 未指定 cid：优先第一个 P（pageNo=1）的缓存，避免误命中后序分 P。
    final tracks = cache.cachedTracksForVideo(bvid: bvid, aid: aid);
    if (tracks.isEmpty) return null;
    return tracks.firstWhere(
      (track) => track.pageNo == 1,
      orElse: () => tracks.first,
    );
  }

  /// 本地已有缓存音频时的播放项（不触发网络请求）。
  PlaybackItem? _localFavoriteItem(
    FavoriteVideo video, {
    required int favoriteFolderId,
    int? cid,
  }) {
    final cached = _cachedLocalForVideo(
      bvid: video.bvid,
      aid: video.aid,
      cid: cid,
    );
    final targetCid = cid != null && cid > 0 ? cid : null;
    final localPath =
        _existingLocalAudio(cached?.localPath) ??
        _existingLocalAudio(video.audioPath) ??
        _existingLocalAudio(
          targetCid == null
              ? _ref
                    .read(favoritesCacheRepositoryProvider)
                    .audioPathFor(bvid: video.bvid, aid: video.aid)
              : null,
        ) ??
        _existingLocalAudio(
          _ref
              .read(favoritesCacheRepositoryProvider)
              .audioPathFor(bvid: video.bvid, aid: video.aid, cid: targetCid),
        );
    if (localPath == null) return null;
    final resolvedCid = cached?.cid ?? targetCid ?? 0;
    final track = cached != null
        ? cached.copyWith(
            localPath: localPath,
            favoriteFolderId: favoriteFolderId,
          )
        : StoredTrack(
            id: '${video.bvid.isEmpty ? 'av${video.aid}' : video.bvid}:$resolvedCid',
            title: video.title.isEmpty ? '未命名视频' : video.title,
            author: video.author,
            coverUrl: video.coverUrl,
            bvid: video.bvid,
            aid: video.aid,
            cid: resolvedCid,
            durationMs:
                (video.durationSeconds < 0 ? 0 : video.durationSeconds) * 1000,
            localPath: localPath,
            favoriteFolderId: favoriteFolderId,
          );
    return PlaybackItem.fromStoredTrack(track, coverPath: video.coverPath);
  }

  /// 播放收藏夹中的视频：多 P 视频整组入队（文件夹）从目标分 P 播；
  /// 单 P 视频若有本地缓存直接离线播放，否则解析后播放并自动缓存。
  Future<ActionResult> playFavoriteVideo(
    FavoriteVideo video, {
    required int favoriteFolderId,
    int? cid,
  }) => _runAction(() async {
    final cachedLocal = _localFavoriteItem(
      video,
      favoriteFolderId: favoriteFolderId,
      cid: cid,
    );
    // 已知单 P（缓存快照 pageCount == 1）直接离线播放，不请求详情接口。
    if (cachedLocal != null && cachedLocal.pageCount == 1) {
      return _playItem(
        cachedLocal,
        title: video.title.isEmpty ? '未命名视频' : video.title,
      );
    }

    // 先解析详情确认分 P：多 P 视频展开全部分 P（已缓存分 P 自动走本地文件）。
    try {
      final detail = await _ref
          .read(videoRepositoryProvider)
          .getVideoDetail(
            bvid: video.bvid.isNotEmpty ? video.bvid : null,
            aid: video.aid > 0 ? video.aid : null,
          )
          .timeout(detailResolveTimeout);
      if (detail.pages.length > 1) {
        final items = _detailQueueItems(
          detail,
          favoriteFolderId: favoriteFolderId,
        );
        var startIndex = 0;
        if (cid != null && cid > 0) {
          final matched = items.indexWhere((item) => item.cid == cid);
          if (matched >= 0) startIndex = matched;
        }
        final coordinator = _ref.read(playbackCoordinatorProvider);
        await coordinator.playQueue(items, startIndex: startIndex);
        if (coordinator.lastPlaybackRolledBack) {
          return const ActionResult.success('已切回正在播放的歌曲');
        }
        if (coordinator.state.hasError &&
            coordinator.state.errorMessage != null) {
          return ActionResult.failure(coordinator.state.errorMessage!);
        }
        return ActionResult.success('正在播放 · ${detail.title}');
      }
    } on BilibiliOfflineException {
      // 断网 / 超时回退本地缓存或占位条目。
    } catch (_) {
      // 详情解析失败回退本地缓存或原播放入口。
    }

    // 断网且全部分 P 已缓存：直接离线播放整组分 P。
    final fullyCached = _fullyCachedLocalItems(
      video,
      favoriteFolderId: favoriteFolderId,
    );
    if (fullyCached != null && fullyCached.length > 1) {
      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playQueue(fullyCached);
      return ActionResult.success('正在离线播放 · ${video.title}');
    }

    // 单 P 或断网：本地已有缓存音频时优先直接离线播放。
    final localItem =
        cachedLocal ??
        _localFavoriteItem(video, favoriteFolderId: favoriteFolderId, cid: cid);
    // 已知是多 P（pageCount > 1）但未走通整组播放时，不直接单曲替换队列，
    // 交给 playEntry 解析详情展开（playEntry 失败时自身也有缓存回退）。
    final knownMultiPage = (localItem?.pageCount ?? 0) > 1;
    if (localItem != null && !knownMultiPage) {
      return _playItem(
        localItem,
        title: video.title.isEmpty ? '未命名视频' : video.title,
      );
    }
    return playEntry(
      bvid: video.bvid,
      aid: video.aid,
      cid: cid,
      favoriteFolderId: favoriteFolderId,
    );
  });

  /// 从收藏夹当前已加载列表播放：以该列表作为队列，并从 [startIndex] 开始。
  ///
  /// 解析每个视频的详情，多 P 视频展开为全部分 P（文件夹）；已缓存分 P
  /// 直接复用本地文件离线播放，解析失败时回退本地缓存或占位条目。
  Future<ActionResult> playFavoriteVideos(
    List<FavoriteVideo> videos, {
    required int favoriteFolderId,
    int startIndex = 0,
  }) => _runAction(() async {
    if (videos.isEmpty) {
      return const ActionResult.failure('收藏夹是空的');
    }
    try {
      final sourceIndex = startIndex.clamp(0, videos.length - 1);
      final targetVideo = videos[sourceIndex];
      final targetLocal = _localFavoriteItem(
        targetVideo,
        favoriteFolderId: favoriteFolderId,
      );
      if (targetLocal != null && targetLocal.pageCount == 1) {
        // 目标为已知单 P（缓存快照明确 pageCount == 1）且本地已缓存：
        // 直接立即离线播放，不请求详情或列表接口。
        // 同时把当前列表中其它已有本地缓存的歌曲排在后面，保证连续播放。
        // 多 P 或分 P 数未知时走下方详情展开，避免只播单个缓存分 P。
        final queueItems = <PlaybackItem>[];
        for (var i = 0; i < videos.length; i++) {
          queueItems.add(
            _localFavoriteItem(videos[i], favoriteFolderId: favoriteFolderId) ??
                PlaybackItem.fromFavoriteVideo(
                  videos[i],
                  favoriteFolderId: favoriteFolderId,
                ),
          );
        }
        final coordinator = _ref.read(playbackCoordinatorProvider);
        await coordinator.playQueue(queueItems, startIndex: sourceIndex);
        if (coordinator.lastPlaybackRolledBack) {
          return const ActionResult.success('已切回正在播放的歌曲');
        }
        if (coordinator.state.hasError &&
            coordinator.state.errorMessage != null) {
          return ActionResult.failure(coordinator.state.errorMessage!);
        }
        final title = targetVideo.title;
        return ActionResult.success(
          '正在离线播放 · ${title.isEmpty ? '未命名视频' : title}',
        );
      }
      final expanded = await _expandFavoriteVideos(
        videos,
        favoriteFolderId: favoriteFolderId,
      );
      final items = expanded.items;
      // 多 P 视频会展开成多个队列项，必须按来源视频的起始位置定位，
      // 不能直接拿收藏夹列表下标当作展开后的队列下标。
      final target = expanded.videoStarts[sourceIndex];
      final coordinator = _ref.read(playbackCoordinatorProvider);
      await coordinator.playQueue(items, startIndex: target);
      if (coordinator.lastPlaybackRolledBack) {
        // 失败提示已由协调器弹出，此处返回静默成功避免二次弹窗。
        return const ActionResult.success('');
      }
      final error = coordinator.state.errorMessage;
      if (coordinator.state.hasError && error != null) {
        return ActionResult.failure(error);
      }
      final title = videos[sourceIndex].title;
      return ActionResult.success('正在播放 · ${title.isEmpty ? '未命名视频' : title}');
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  });

  Future<ActionResult> playStoredTrack(StoredTrack track) => _runAction(
    () => _playItem(PlaybackItem.fromStoredTrack(track), title: track.title),
  );

  Future<ActionResult> enqueueStoredTrack(
    StoredTrack track, {
    bool playNext = false,
  }) => _runAction(() async {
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
  });

  Future<ActionResult> playStoredTracks(
    List<StoredTrack> tracks, {
    int startIndex = 0,
  }) => _runAction(() async {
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
  });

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
  /// 会依次拉取收藏夹的全部分页并解析每个视频的详情；多 P 视频会把全部
  /// 分 P 展开为队列项（文件夹），无法解析的单个视频会被跳过，避免一个
  /// 失效条目导致整个收藏夹无法播放。
  Future<ActionResult> playFavoriteFolder({
    required int mediaId,
    String? folderTitle,
    String? startBvid,
    int? startAid,
  }) => _runAction(() async {
    try {
      List<FavoriteVideo> videos;
      try {
        videos = await _favoriteVideosForFolder(mediaId);
      } on BilibiliOfflineException {
        // 断网拉取完整收藏夹失败：回退本地快照，仅播放已缓存到本地的歌曲。
        videos =
            _ref
                .read(favoritesCacheRepositoryProvider)
                .load()
                ?.pages[mediaId]
                ?.items ??
            const <FavoriteVideo>[];
        final localItems = <PlaybackItem>[];
        for (final video in videos) {
          final item = _localFavoriteItem(video, favoriteFolderId: mediaId);
          if (item != null) localItems.add(item);
        }
        if (localItems.isEmpty) {
          return const ActionResult.failure('当前无网络连接，该收藏夹暂无已缓存的歌曲可离线播放');
        }
        final coordinator = _ref.read(playbackCoordinatorProvider);
        await coordinator.playQueue(localItems, startIndex: 0);
        if (coordinator.state.hasError &&
            coordinator.state.errorMessage != null) {
          return ActionResult.failure(coordinator.state.errorMessage!);
        }
        return ActionResult.success('正在离线播放 ${localItems.length} 首已缓存歌曲');
      }
      if (videos.isEmpty) {
        return const ActionResult.failure('收藏夹是空的');
      }

      final expanded = await _expandFavoriteVideos(
        videos,
        favoriteFolderId: mediaId,
      );
      final items = expanded.items;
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
      if (coordinator.lastPlaybackRolledBack) {
        // 失败提示已由协调器弹出，此处返回静默成功避免二次弹窗。
        return const ActionResult.success('');
      }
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
  });

  /// 把收藏夹条目解析为完整队列项；多 P 视频展开为全部分 P。
  ///
  /// 断网优先：本地已有缓存且曲目快照带分 P 总数（`pageCount`）且已全部
  /// 缓存完成时，直接复用本地文件不再请求网络（多 P 完整展开为多个条目）。
  /// 其余情况解析详情判断分 P 数——多 P 视频逐分 P 构造队列项（已缓存的
  /// 分 P 播放时自动走本地文件）；单 P 视频沿用本地缓存捷径或解析出的条目；
  /// 解析失败时回退本地缓存 / 占位条目（播放时再解析）。
  Future<({List<PlaybackItem> items, List<int> videoStarts, int expandedCount})>
  _expandFavoriteVideos(
    List<FavoriteVideo> videos, {
    required int favoriteFolderId,
  }) async {
    return _expandFavoriteVideosBody(videos, favoriteFolderId).timeout(
      listExpandTimeout,
      onTimeout: () => throw const BilibiliOfflineException(
        BilibiliOfflineException.timeoutMessage,
        isTimeout: true,
      ),
    );
  }

  Future<({List<PlaybackItem> items, List<int> videoStarts, int expandedCount})>
  _expandFavoriteVideosBody(
    List<FavoriteVideo> videos,
    int favoriteFolderId,
  ) async {
    final repository = _ref.read(videoRepositoryProvider);
    final items = <PlaybackItem>[];
    final videoStarts = <int>[];
    var expandedCount = 0;
    var offlineDetected = false;
    for (final video in videos) {
      videoStarts.add(items.length);
      // 断网 / 离线优先：全部分 P 都已缓存时直接用本地文件（多 P 完整展开）。
      final fullyCached = _fullyCachedLocalItems(
        video,
        favoriteFolderId: favoriteFolderId,
      );
      if (fullyCached != null) {
        items.addAll(fullyCached);
        expandedCount += fullyCached.length - 1;
        continue;
      }
      if (offlineDetected) {
        items.add(
          _localFavoriteItem(video, favoriteFolderId: favoriteFolderId) ??
              PlaybackItem.fromFavoriteVideo(
                video,
                favoriteFolderId: favoriteFolderId,
              ),
        );
        continue;
      }
      VideoDetail? detail;
      try {
        detail = await repository.getVideoDetail(
          bvid: video.bvid.isNotEmpty ? video.bvid : null,
          aid: video.aid > 0 ? video.aid : null,
        );
      } on BilibiliOfflineException {
        // 断网 / 超时立即终止后续详情请求（后续视频不再串行等超时）。
        offlineDetected = true;
        items.add(
          _localFavoriteItem(video, favoriteFolderId: favoriteFolderId) ??
              PlaybackItem.fromFavoriteVideo(
                video,
                favoriteFolderId: favoriteFolderId,
              ),
        );
        continue;
      } catch (_) {
        detail = null;
      }
      final pages = (detail != null && detail.pages.length > 1)
          ? detail.pages.toList()
          : null;
      if (detail == null || pages == null) {
        // 单 P 或解析失败：本地缓存优先，否则占位条目。
        items.add(
          _localFavoriteItem(video, favoriteFolderId: favoriteFolderId) ??
              PlaybackItem.fromFavoriteVideo(
                video,
                favoriteFolderId: favoriteFolderId,
              ),
        );
        continue;
      }
      expandedCount += pages.length - 1;
      for (final pageInfo in pages) {
        items.add(
          PlaybackItem.fromVideoDetail(
            detail: detail,
            cid: pageInfo.cid,
            favoriteFolderId: favoriteFolderId,
            pageInfo: pageInfo,
          ),
        );
      }
    }
    return (
      items: items,
      videoStarts: videoStarts,
      expandedCount: expandedCount,
    );
  }

  /// 本地缓存且已知分 P 总数、并全部缓存完成时的离线播放项列表。
  ///
  /// 多 P 视频返回全部分 P 的本地条目（从第一个 P 开始播）；单 P 返回单个条目；
  /// 旧版本缓存没有分 P 总数信息，返回 null 走详情解析确认。
  List<PlaybackItem>? _fullyCachedLocalItems(
    FavoriteVideo video, {
    required int favoriteFolderId,
  }) {
    final pageCount = _cachedTrack(bvid: video.bvid, aid: video.aid)?.pageCount;
    if (pageCount == null || pageCount <= 0) return null;
    final cachedTracks = _ref
        .read(cacheControllerProvider.notifier)
        .cachedTracksForVideo(bvid: video.bvid, aid: video.aid);
    if (pageCount == 1) {
      if (cachedTracks.isEmpty) return null;
      return [
        PlaybackItem.fromStoredTrack(
          cachedTracks.first.copyWith(favoriteFolderId: favoriteFolderId),
          coverPath: video.coverPath,
        ),
      ];
    }
    if (cachedTracks.length < pageCount) return null;
    return [
      for (final track in cachedTracks.take(pageCount))
        PlaybackItem.fromStoredTrack(
          track.copyWith(favoriteFolderId: favoriteFolderId),
          coverPath: video.coverPath,
        ),
    ];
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

  /// 把视频条目解析为本地曲目快照（不播放）。
  Future<StoredTrack> resolveTrack({
    String? bvid,
    int? aid,
    int? page,
    int? cid,
  }) async {
    final detail = await _ref
        .read(videoRepositoryProvider)
        .getVideoDetail(
          bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
          aid: aid != null && aid > 0 ? aid : null,
        );
    return playbackItemFromDetail(
      detail,
      page: page ?? resolvePageForCid(detail, cid),
    ).toStoredTrack();
  }

  Future<ActionResult> addEntryToFavorites({
    required int aid,
    required int mediaId,
    String? folderTitle,
  }) => _runAction(() async {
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
  });

  /// 缓存指定视频的默认最佳音质，完成后可在收藏夹断网播放。
  ///
  /// 多 P 视频会把全部分 P 依次加入缓存队列；已缓存完成的分 P 自动跳过。
  Future<ActionResult> cacheEntry({
    String? bvid,
    int? aid,
    int? favoriteFolderId,
  }) => _runAction(() async {
    if (favoriteFolderId == null) {
      return const ActionResult.failure('仅支持缓存收藏夹中的视频');
    }
    try {
      final detail = await _ref
          .read(videoRepositoryProvider)
          .getVideoDetail(
            bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
            aid: aid != null && aid > 0 ? aid : null,
          );
      final cache = _ref.read(cacheControllerProvider.notifier);
      final pages = detail.pages.length > 1
          ? detail.pages.toList()
          : <VideoPage>[
              VideoPage(
                cid: detail.cid,
                page: 1,
                part: detail.title,
                durationSeconds: detail.durationSeconds,
              ),
            ];
      var enqueued = 0;
      String? qualityLabel;
      for (final pageInfo in pages) {
        // 已完成的分 P 跳过。
        if (_cachedTrack(
              bvid: detail.bvid,
              aid: detail.aid,
              cid: pageInfo.cid,
            ) !=
            null) {
          continue;
        }
        final playUrl = await _ref
            .read(audioStreamRepositoryProvider)
            .resolve(bvid: detail.bvid, aid: detail.aid, cid: pageInfo.cid);
        final stream = playUrl.bestAudio;
        if (stream == null) continue;
        qualityLabel ??= stream.qualityLabel;
        final item = PlaybackItem.fromVideoDetail(
          detail: detail,
          cid: pageInfo.cid,
          favoriteFolderId: favoriteFolderId,
          pageInfo: detail.pages.length > 1 ? pageInfo : null,
        );
        if (await cache.enqueue(item, stream)) enqueued++;
      }
      if (enqueued == 0) {
        return const ActionResult.success('所有分 P 均已缓存，可离线播放');
      }
      return ActionResult.success(
        detail.pages.length > 1
            ? '已开始缓存 $enqueued 个分 P · ${qualityLabel ?? '最佳音质'}'
            : '已开始缓存 · ${qualityLabel ?? '最佳音质'}',
      );
    } catch (error) {
      return ActionResult.failure(errorMessageFor(error));
    }
  });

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
