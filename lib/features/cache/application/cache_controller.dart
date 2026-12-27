import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/storage/app_paths.dart';
import '../../../core/network/network_providers.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/cache_task.dart';
import '../../../data/models/local_library.dart';
import '../../../data/models/user_content.dart';
import '../../../data/repositories/local_library_repository.dart';
import '../../player/domain/playback_item.dart';
import '../../favorites/application/favorites_controller.dart';
import 'cache_naming.dart';

/// 收藏夹音频缓存控制器：排队、进度、暂停 / 继续、重试、删除与清理全部。
class CacheController extends Notifier<List<CacheTask>> {
  final Map<String, CancelToken> _tokens = {};
  final Map<String, String> _cancelReasons = {};
  final Map<String, Future<void>> _running = {};

  @override
  List<CacheTask> build() {
    final repository = ref.watch(localLibraryRepositoryProvider);
    ref.onDispose(() {
      for (final token in _tokens.values) {
        token.cancel('dispose');
      }
      _tokens.clear();
    });
    final loaded = repository.loadCacheTasks();
    final normalized = <CacheTask>[];
    var changed = false;
    for (final task in loaded) {
      if (task.status == CacheStatus.caching ||
          task.status == CacheStatus.queued) {
        changed = true;
        normalized.add(task.copyWith(status: CacheStatus.paused));
        continue;
      }
      if (task.status == CacheStatus.completed &&
          (task.localPath == null || !File(task.localPath!).existsSync())) {
        changed = true;
        normalized.add(
          task.copyWith(
            status: CacheStatus.failed,
            errorMessage: '缓存文件已丢失，请重新缓存',
          ),
        );
        continue;
      }
      normalized.add(task);
    }
    if (changed) {
      unawaited(repository.saveCacheTasks(normalized));
    }
    return normalized;
  }

  Future<void> _persist() =>
      ref.read(localLibraryRepositoryProvider).saveCacheTasks(state);

  CacheTask? _byId(String id) {
    for (final task in state) {
      if (task.id == id) return task;
    }
    return null;
  }

  void _update(
    String id,
    CacheTask Function(CacheTask task) transform, {
    bool persist = false,
  }) {
    final index = state.indexWhere((task) => task.id == id);
    if (index < 0) return;
    final next = [...state];
    next[index] = transform(next[index]);
    state = List.unmodifiable(next);
    if (persist) unawaited(_persist());
  }

  /// 查找该视频已缓存完成的本地曲目。
  ///
  /// 提供 [cid] 时只返回同一分 P 的缓存，避免多 P 视频的其他分 P 被第一个 P
  /// 的本地音频误用。
  StoredTrack? cachedTrackFor({String? bvid, int? aid, int? cid}) {
    for (final task in state) {
      if (task.status != CacheStatus.completed) continue;
      final path = task.localPath;
      if (path == null || path.isEmpty || !File(path).existsSync()) continue;
      if (cid != null &&
          cid > 0 &&
          task.track.cid > 0 &&
          task.track.cid != cid) {
        continue;
      }
      final matchesBvid =
          bvid != null && bvid.isNotEmpty && task.track.bvid == bvid;
      final matchesAid = aid != null && aid > 0 && task.track.aid == aid;
      if (matchesBvid || matchesAid) {
        return task.track.copyWith(localPath: path);
      }
    }
    return null;
  }

  /// 返回该视频所有已缓存完成的本地曲目（按分 P 序号、cid 升序排列）。
  List<StoredTrack> cachedTracksForVideo({String? bvid, int? aid}) {
    final tracks = <StoredTrack>[];
    for (final task in state) {
      if (task.status != CacheStatus.completed) continue;
      final path = task.localPath;
      if (path == null || path.isEmpty || !File(path).existsSync()) continue;
      final matchesBvid =
          bvid != null && bvid.isNotEmpty && task.track.bvid == bvid;
      final matchesAid = aid != null && aid > 0 && task.track.aid == aid;
      if (matchesBvid || matchesAid) {
        tracks.add(task.track.copyWith(localPath: path));
      }
    }
    tracks.sort((a, b) {
      final cmp = (a.pageNo ?? 0).compareTo(b.pageNo ?? 0);
      return cmp != 0 ? cmp : a.cid.compareTo(b.cid);
    });
    return tracks;
  }

  /// 汇总该视频全部分 P 的缓存任务状态（列表缓存按钮的聚合展示用）。
  ///
  /// 返回已完成 / 总计的任务数；[totalPages] 为已知分 P 总数时按它补齐
  /// 尚未入队的分 P，使聚合进度能反映"全部缓存"的目标。
  ({int completed, int total, CacheTask? active, bool allCompleted})
  cacheSummaryFor(String? bvid, int aid, {int? totalPages}) {
    final tasks = [
      for (final task in state)
        if (_matchesTrack(task.track, bvid, aid) ||
            (bvid != null && task.track.bvid == bvid) ||
            (aid > 0 && task.track.aid == aid))
          task,
    ];
    var completed = 0;
    CacheTask? active;
    final seenCids = <int>{};
    for (final task in tasks) {
      seenCids.add(task.track.cid);
      switch (task.status) {
        case CacheStatus.completed:
          completed++;
        case CacheStatus.queued || CacheStatus.caching:
          active ??= task;
        case CacheStatus.paused || CacheStatus.failed:
          active ??= task;
      }
    }
    final total = totalPages != null && totalPages > tasks.length
        ? totalPages
        : tasks.length;
    return (
      completed: completed,
      total: total,
      active: active,
      allCompleted: completed >= total && total > 0,
    );
  }

  /// 播放入口自动缓存：仅收藏夹来源曲目开始播放时下载音频到所属收藏夹目录，
  /// 搜索 / 历史 / 空间等非收藏夹曲目不缓存到本地。
  Future<void> autoCachePlayed(PlaybackItem item) async {
    if (item.isLocal || item.favoriteFolderId == null) return;
    final favorites = ref.read(favoritesCacheRepositoryProvider);
    if (cachedTrackFor(bvid: item.bvid, aid: item.aid, cid: item.cid) != null ||
        favorites.audioPathFor(bvid: item.bvid, aid: item.aid, cid: item.cid) !=
            null) {
      return;
    }
    for (final task in state) {
      if (task.status == CacheStatus.failed) continue;
      // 多 P 视频按分 P 去重：其他分 P 未缓存时仍然入队。
      if (item.cid > 0 && task.track.cid > 0 && task.track.cid != item.cid) {
        continue;
      }
      if (_matchesTrack(task.track, item.bvid, item.aid)) return;
    }
    var targetItem = item;
    if (targetItem.cid <= 0) {
      try {
        final detail = await ref
            .read(videoRepositoryProvider)
            .getVideoDetail(
              bvid: item.bvid.isEmpty ? null : item.bvid,
              aid: item.aid > 0 ? item.aid : null,
            );
        if (detail.cid <= 0) return;
        targetItem = item.withResolvedCid(detail.cid);
      } catch (_) {
        return;
      }
    }
    // 未带分 P 总数的曲目（单 P 或旧入口）解析详情补齐 pageCount。
    if (targetItem.pageCount == null) {
      try {
        final detail = await ref
            .read(videoRepositoryProvider)
            .getVideoDetail(
              bvid: targetItem.bvid.isEmpty ? null : targetItem.bvid,
              aid: targetItem.aid > 0 ? targetItem.aid : null,
            );
        final pages = detail.pages;
        targetItem = targetItem.withResolvedCid(
          targetItem.cid,
          pageInfo: pages.length > 1
              ? pages.where((p) => p.cid == targetItem.cid).firstOrNull
              : null,
          pageCount: pages.length > 1 ? pages.length : 1,
        );
      } catch (_) {
        // 详情不可用时按原样入队。
      }
    }
    try {
      final result = await ref
          .read(audioStreamRepositoryProvider)
          .resolve(
            bvid: targetItem.bvid.isEmpty ? null : targetItem.bvid,
            aid: targetItem.aid > 0 ? targetItem.aid : null,
            cid: targetItem.cid,
          );
      final stream = result.bestAudio;
      if (stream == null) return;
      await enqueue(targetItem, stream);
    } catch (_) {
      // 自动缓存失败不打断播放
    }
  }

  bool _matchesTrack(StoredTrack track, String? bvid, int? aid) {
    final matchesBvid = bvid != null && bvid.isNotEmpty && track.bvid == bvid;
    final matchesAid = aid != null && aid > 0 && track.aid == aid;
    return matchesBvid || matchesAid;
  }

  /// 创建缓存任务；相同曲目与音质已存在且未失败时返回 false。
  ///
  /// 仅收藏夹来源曲目允许缓存到本地（`favoriteFolderId` 非空）。
  Future<bool> enqueue(PlaybackItem item, AudioStream stream) async {
    if (item.isLocal || item.favoriteFolderId == null) return false;
    final track = item.toStoredTrack();
    final taskId = '${track.id}|${stream.id}|${stream.source.name}';
    final existing = _byId(taskId);
    if (existing != null &&
        existing.status != CacheStatus.failed &&
        existing.status != CacheStatus.paused) {
      return false;
    }
    final task = CacheTask(
      id: taskId,
      track: track,
      streamId: stream.id,
      qualityLabel: stream.qualityLabel,
      status: CacheStatus.queued,
      receivedBytes: existing?.receivedBytes ?? 0,
      totalBytes: existing?.totalBytes ?? 0,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      localPath: existing?.localPath,
    );
    if (existing != null) {
      final index = state.indexWhere((t) => t.id == taskId);
      final next = [...state];
      next[index] = task;
      state = List.unmodifiable(next);
    } else {
      state = List.unmodifiable([task, ...state]);
    }
    await _persist();
    _start(taskId);
    return true;
  }

  void _start(String taskId) {
    final future = _run(taskId).whenComplete(() {
      _running.remove(taskId);
    });
    _running[taskId] = future;
    unawaited(future);
  }

  /// 暂停缓存。
  Future<void> pause(String taskId) async {
    final task = _byId(taskId);
    if (task == null) return;
    if (task.status != CacheStatus.caching &&
        task.status != CacheStatus.queued) {
      return;
    }
    _cancelReasons[taskId] = 'pause';
    _tokens[taskId]?.cancel('pause');
    _tokens.remove(taskId);
    _update(
      taskId,
      (t) => t.copyWith(
        status: CacheStatus.paused,
        receivedBytes: t.receivedBytes,
      ),
      persist: true,
    );
  }

  /// 继续 / 重试缓存；从已有文件大小断点续传，必要时重新解析音频地址。
  Future<void> resume(String taskId) async {
    final task = _byId(taskId);
    if (task == null) return;
    if (task.status == CacheStatus.caching ||
        task.status == CacheStatus.queued ||
        task.status == CacheStatus.completed) {
      return;
    }
    _update(
      taskId,
      (t) => t.copyWith(status: CacheStatus.queued, clearError: true),
      persist: true,
    );
    _start(taskId);
  }

  Future<void> retry(String taskId) => resume(taskId);

  /// 删除单个缓存任务及其本地文件。
  Future<void> deleteTask(String taskId) async {
    final task = _byId(taskId);
    if (task == null) return;
    _cancelReasons[taskId] = 'delete';
    _tokens[taskId]?.cancel('delete');
    _tokens.remove(taskId);
    state = List.unmodifiable(state.where((t) => t.id != taskId));
    await _persist();
    final path = task.localPath;
    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (file.existsSync()) await file.delete();
      } catch (_) {
        // 忽略删除失败
      }
    }
  }

  /// 清除移出收藏夹视频的缓存任务、本地音频与收藏夹快照引用。
  Future<void> clearCacheForVideos(
    Iterable<FavoriteVideo> videos, {
    required int folderId,
  }) async {
    final list = videos.toList();
    if (list.isEmpty) return;

    bool matchesTrack(StoredTrack track) {
      for (final video in list) {
        if (video.bvid.isNotEmpty && track.bvid == video.bvid) return true;
        if (video.aid > 0 && track.aid == video.aid) return true;
      }
      return false;
    }

    final removedTasks = [
      for (final task in state)
        if (matchesTrack(task.track)) task,
    ];
    final removedIds = removedTasks.map((task) => task.id).toSet();
    final running = <Future<void>>[];
    for (final task in removedTasks) {
      _cancelReasons[task.id] = 'delete';
      _tokens[task.id]?.cancel('delete');
      _tokens.remove(task.id);
      final future = _running[task.id];
      if (future != null) running.add(future);
    }
    if (removedTasks.isNotEmpty) {
      state = List.unmodifiable(
        state.where((task) => !removedIds.contains(task.id)),
      );
      await _persist();
      for (final future in running) {
        try {
          await future.timeout(const Duration(seconds: 5));
        } catch (_) {
          // 忽略取消失败或超时
        }
      }
    }

    final filePaths = <String>{
      for (final task in removedTasks)
        if (task.localPath != null && task.localPath!.isNotEmpty)
          task.localPath!,
      for (final video in list)
        if (video.audioPath != null && video.audioPath!.isNotEmpty)
          video.audioPath!,
    };
    for (final path in filePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) await file.delete();
      } catch (_) {
        // 忽略单个文件删除失败
      }
    }
    try {
      await ref
          .read(favoritesCacheRepositoryProvider)
          .clearRemovedVideos(folderId: folderId, videos: list);
    } catch (_) {
      // 清理收藏夹快照与缩略图失败不影响移出收藏夹
    }
  }

  /// 统计已缓存音频的总字节数：优先用任务记录的 receivedBytes，
  /// 记录缺失时回退到实际文件大小，供设置页展示缓存体积。
  int totalCachedBytes() {
    var total = 0;
    for (final task in state) {
      if (task.status != CacheStatus.completed) continue;
      if (task.receivedBytes > 0) {
        total += task.receivedBytes;
        continue;
      }
      final path = task.localPath;
      if (path == null || path.isEmpty) continue;
      try {
        final file = File(path);
        if (file.existsSync()) total += file.lengthSync();
      } catch (_) {
        // 单个文件统计失败不影响整体
      }
    }
    return total;
  }

  /// 清理全部缓存：取消进行中的任务，删除歌曲音频、缓存任务记录、
  /// 收藏夹列表快照与缩略图。
  Future<void> clearAll() async {
    final tasks = [...state];
    final futures = _running.values.toList();
    for (final task in tasks) {
      _cancelReasons[task.id] = 'clear';
      _tokens[task.id]?.cancel('clear');
    }
    _tokens.clear();
    state = const [];
    await _persist();
    if (futures.isNotEmpty) {
      try {
        await Future.wait(futures.map((future) => future.catchError((_) {})))
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // 忽略等待超时
      }
    }
    for (final task in tasks) {
      final path = task.localPath;
      if (path == null || path.isEmpty) continue;
      try {
        final file = File(path);
        if (file.existsSync()) await file.delete();
      } catch (_) {
        // 忽略删除失败
      }
    }
    // 一并清理收藏夹列表快照（favorites.json）、缩略图与全部收藏夹缓存文件。
    try {
      await ref.read(favoritesCacheRepositoryProvider).clear();
    } catch (_) {
      // 收藏夹缓存目录不可用时不影响音频清理结果
    }
    ref.invalidate(favoritesControllerProvider);
    ref.invalidate(favoriteFoldersProvider);
  }

  AudioStream? _selectStream(List<AudioStream> streams, CacheTask task) {
    for (final stream in streams) {
      if (stream.id == task.streamId) return stream;
    }
    return streams.isEmpty ? null : streams.first;
  }

  Future<void> _run(String taskId) async {
    var task = _byId(taskId);
    if (task == null) return;
    if (_tokens.containsKey(taskId)) return;

    _update(
      taskId,
      (t) => t.copyWith(status: CacheStatus.caching, clearError: true),
      persist: true,
    );

    final cancelToken = CancelToken();
    _tokens[taskId] = cancelToken;
    _cancelReasons.remove(taskId);

    IOSink? sink;
    var received = 0;
    String? savePath;

    try {
      final result = await ref
          .read(audioStreamRepositoryProvider)
          .resolve(
            bvid: task.track.bvid.isEmpty ? null : task.track.bvid,
            aid: task.track.aid > 0 ? task.track.aid : null,
            cid: task.track.cid,
            forceRefresh: true,
          );
      task = _byId(taskId);
      if (task == null) return;
      final stream = _selectStream(result.audioStreams, task);
      if (stream == null) {
        throw const BilibiliNotFoundException('没有可缓存的音频流');
      }

      final paths = ref.read(appStoragePathsProvider);
      final folderKey = ref
          .read(favoritesCacheRepositoryProvider)
          .folderKeyForTrack(
            bvid: task.track.bvid,
            aid: task.track.aid,
            folderId: task.track.favoriteFolderId,
          );
      final directory = paths.folderDirectory(folderKey);
      savePath =
          task.localPath ??
          '${directory.path}${Platform.pathSeparator}${autoCacheAudioFileName(task.track, stream)}';
      if (task.localPath != savePath) {
        _update(taskId, (t) => t.copyWith(localPath: savePath), persist: true);
      }
      final file = File(savePath);
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      final existingLength = file.existsSync() ? await file.length() : 0;
      final knownTotal = task.totalBytes;
      if (existingLength > 0 &&
          knownTotal > 0 &&
          existingLength >= knownTotal) {
        await _complete(taskId, savePath);
        return;
      }

      final response = await ref
          .read(dioProvider)
          .get<ResponseBody>(
            stream.baseUrl,
            options: Options(
              responseType: ResponseType.stream,
              followRedirects: true,
              validateStatus: (status) =>
                  status != null && (status == 200 || status == 206),
              headers: {
                ...stream.headers,
                if (existingLength > 0) 'Range': 'bytes=$existingLength-',
                'Accept': '*/*',
              },
            ),
            cancelToken: cancelToken,
          );
      final status = response.statusCode ?? 200;
      final append = status == 206 && existingLength > 0;
      final offset = append ? existingLength : 0;
      final contentLength = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      final total = contentLength == null ? 0 : offset + contentLength;

      final body = response.data;
      if (body == null) {
        throw const BilibiliNetworkException('缓存响应为空');
      }
      received = offset;
      sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      var lastPublish = DateTime.now();
      await for (final chunk in body.stream) {
        if (cancelToken.isCancelled) break;
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastPublish).inMilliseconds >= 180) {
          lastPublish = now;
          _update(
            taskId,
            (t) => t.copyWith(
              status: CacheStatus.caching,
              receivedBytes: received,
              totalBytes: total > 0 ? total : t.totalBytes,
            ),
          );
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (cancelToken.isCancelled) {
        final reason = _cancelReasons[taskId];
        if (reason != 'delete' && reason != 'dispose' && reason != 'clear') {
          _update(
            taskId,
            (t) =>
                t.copyWith(status: CacheStatus.paused, receivedBytes: received),
            persist: true,
          );
        }
        return;
      }

      final actualLength = await file.length();
      if (total > 0 && actualLength < total) {
        throw const BilibiliNetworkException('缓存未完成，请继续');
      }
      await _complete(taskId, savePath);
    } catch (error) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      final reason = _cancelReasons[taskId];
      if (cancelToken.isCancelled) {
        if (reason != 'delete' && reason != 'dispose' && reason != 'clear') {
          _update(
            taskId,
            (t) => t.copyWith(
              status: CacheStatus.paused,
              receivedBytes: received > 0 ? received : t.receivedBytes,
            ),
            persist: true,
          );
        }
        return;
      }
      _update(
        taskId,
        (t) => t.copyWith(
          status: CacheStatus.failed,
          receivedBytes: received > 0 ? received : t.receivedBytes,
          errorMessage: error is BilibiliException
              ? error.message
              : errorMessageFor(error),
        ),
        persist: true,
      );
    } finally {
      _tokens.remove(taskId);
      _cancelReasons.remove(taskId);
    }
  }

  Future<void> _complete(String taskId, String savePath) async {
    final task = _byId(taskId);
    if (task == null) return;
    final size = await File(savePath).length();
    try {
      ref
          .read(favoritesCacheRepositoryProvider)
          .recordAudioFile(task.track, savePath);
    } catch (_) {
      // JSON 引用更新失败不影响本地文件已缓存
    }
    _update(
      taskId,
      (t) => t.copyWith(
        status: CacheStatus.completed,
        receivedBytes: size,
        totalBytes: size,
        localPath: savePath,
        clearError: true,
      ),
      persist: true,
    );
  }
}

final cacheControllerProvider =
    NotifierProvider<CacheController, List<CacheTask>>(CacheController.new);
