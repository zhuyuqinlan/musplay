import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/network/network_providers.dart';
import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/download_task.dart';
import '../../../data/models/local_library.dart';
import '../../player/domain/playback_item.dart';
import '../../playlist/application/local_library_controller.dart';
import 'download_naming.dart';

/// 下载目录（应用支持目录下的 downloads 子目录）。
final downloadsDirectoryProvider = Provider<Future<Directory>>((ref) async {
  final base = await getApplicationSupportDirectory();
  final directory = Directory(
    '${base.path}${Platform.pathSeparator}downloads',
  );
  if (!directory.existsSync()) {
    await directory.create(recursive: true);
  }
  return directory;
});

/// 下载任务控制器：队列、进度、暂停 / 继续、重试、删除与本地曲库联动。
class DownloadController extends Notifier<List<DownloadTask>> {
  final Map<String, CancelToken> _tokens = {};
  final Map<String, String> _cancelReasons = {};

  @override
  List<DownloadTask> build() {
    final repository = ref.watch(localLibraryRepositoryProvider);
    ref.onDispose(() {
      for (final token in _tokens.values) {
        token.cancel('dispose');
      }
      _tokens.clear();
    });
    final loaded = repository.loadDownloads();
    final normalized = <DownloadTask>[];
    var changed = false;
    for (final task in loaded) {
      if (task.status == DownloadStatus.downloading ||
          task.status == DownloadStatus.queued) {
        changed = true;
        normalized.add(task.copyWith(status: DownloadStatus.paused));
        continue;
      }
      if (task.status == DownloadStatus.completed &&
          (task.localPath == null || !File(task.localPath!).existsSync())) {
        changed = true;
        normalized.add(
          task.copyWith(
            status: DownloadStatus.failed,
            errorMessage: '本地文件已丢失，请重新下载',
          ),
        );
        continue;
      }
      normalized.add(task);
    }
    if (changed) {
      unawaited(repository.saveDownloads(normalized));
    }
    return normalized;
  }

  Future<void> _persist() =>
      ref.read(localLibraryRepositoryProvider).saveDownloads(state);

  DownloadTask? _byId(String id) {
    for (final task in state) {
      if (task.id == id) return task;
    }
    return null;
  }

  void _update(
    String id,
    DownloadTask Function(DownloadTask task) transform, {
    bool persist = false,
  }) {
    final index = state.indexWhere((task) => task.id == id);
    if (index < 0) return;
    final next = [...state];
    next[index] = transform(next[index]);
    state = List.unmodifiable(next);
    if (persist) unawaited(_persist());
  }

  /// 创建下载任务；相同曲目与音质已存在时返回 false。
  Future<bool> enqueue(PlaybackItem item, AudioStream stream) async {
    if (item.isLocal) return false;
    final track = item.toStoredTrack();
    final taskId = '${track.id}|${stream.id}|${stream.source.name}';
    final existing = _byId(taskId);
    if (existing != null &&
        existing.status != DownloadStatus.failed &&
        existing.status != DownloadStatus.paused) {
      return false;
    }
    final task = DownloadTask(
      id: taskId,
      track: track,
      streamId: stream.id,
      qualityLabel: stream.qualityLabel,
      status: DownloadStatus.queued,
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
    unawaited(_run(taskId));
    return true;
  }

  /// 暂停下载。
  Future<void> pause(String taskId) async {
    final task = _byId(taskId);
    if (task == null) return;
    if (task.status != DownloadStatus.downloading &&
        task.status != DownloadStatus.queued) {
      return;
    }
    _cancelReasons[taskId] = 'pause';
    _tokens[taskId]?.cancel('pause');
    _tokens.remove(taskId);
    _update(
      taskId,
      (t) => t.copyWith(
        status: DownloadStatus.paused,
        receivedBytes: t.receivedBytes,
      ),
      persist: true,
    );
  }

  /// 继续 / 重试下载；从已有文件大小断点续传，必要时重新解析音频地址。
  Future<void> resume(String taskId) async {
    final task = _byId(taskId);
    if (task == null) return;
    if (task.status == DownloadStatus.downloading ||
        task.status == DownloadStatus.queued ||
        task.status == DownloadStatus.completed) {
      return;
    }
    _update(
      taskId,
      (t) => t.copyWith(status: DownloadStatus.queued, clearError: true),
      persist: true,
    );
    await _run(taskId);
  }

  Future<void> retry(String taskId) => resume(taskId);

  /// 删除任务及其本地文件。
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
      final library = ref.read(localLibraryControllerProvider.notifier);
      final matches = ref
          .read(localLibraryControllerProvider)
          .localTracks
          .where((track) => track.localPath == path)
          .toList();
      for (final track in matches) {
        await library.removeLocalTrack(track.id);
      }
    }
  }

  Future<void> clearCompleted() async {
    state = List.unmodifiable(
      state.where((task) => task.status != DownloadStatus.completed),
    );
    await _persist();
  }

  AudioStream? _selectStream(List<AudioStream> streams, DownloadTask task) {
    for (final stream in streams) {
      if (stream.id == task.streamId) return stream;
    }
    return streams.isEmpty ? null : streams.first;
  }

  Future<void> _run(String taskId) async {
    var task = _byId(taskId);
    if (task == null) return;
    if (_tokens.containsKey(taskId)) return;

    final track = task.track;
    if (track.localPath != null && track.localPath!.isNotEmpty) return;

    _update(
      taskId,
      (t) => t.copyWith(status: DownloadStatus.downloading, clearError: true),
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
            bvid: track.bvid.isEmpty ? null : track.bvid,
            aid: track.aid > 0 ? track.aid : null,
            cid: track.cid,
            forceRefresh: true,
          );
      task = _byId(taskId);
      if (task == null) return;
      final stream = _selectStream(result.audioStreams, task);
      if (stream == null) {
        throw const BilibiliNotFoundException('没有可下载的音频流');
      }

      final directory = await ref.read(downloadsDirectoryProvider);
      savePath =
          task.localPath ??
          '${directory.path}${Platform.pathSeparator}${downloadFileName(track, stream)}';
      if (task.localPath != savePath) {
        _update(
          taskId,
          (t) => t.copyWith(localPath: savePath),
          persist: true,
        );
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
        await _complete(taskId, savePath, stream, existingLength);
        return;
      }

      final response = await ref.read(dioProvider).get<ResponseBody>(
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
      final total = contentLength == null
          ? 0
          : offset + contentLength;

      final body = response.data;
      if (body == null) {
        throw const BilibiliNetworkException('下载响应为空');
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
              status: DownloadStatus.downloading,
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
        if (reason != 'delete' && reason != 'dispose') {
          _update(
            taskId,
            (t) => t.copyWith(
              status: DownloadStatus.paused,
              receivedBytes: received,
            ),
            persist: true,
          );
        }
        return;
      }

      final actualLength = await file.length();
      if (total > 0 && actualLength < total) {
        throw const BilibiliNetworkException('下载未完成，请继续');
      }
      await _complete(taskId, savePath, stream, actualLength);
    } catch (error) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      final reason = _cancelReasons[taskId];
      if (cancelToken.isCancelled) {
        if (reason != 'delete' && reason != 'dispose') {
          _update(
            taskId,
            (t) => t.copyWith(
              status: DownloadStatus.paused,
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
          status: DownloadStatus.failed,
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

  Future<void> _complete(
    String taskId,
    String savePath,
    AudioStream stream,
    int size,
  ) async {
    final task = _byId(taskId);
    if (task == null) return;
    _update(
      taskId,
      (t) => t.copyWith(
        status: DownloadStatus.completed,
        receivedBytes: size,
        totalBytes: size,
        localPath: savePath,
        clearError: true,
      ),
      persist: true,
    );
    final stored = StoredTrack(
      id: task.track.id,
      title: task.track.title,
      author: task.track.author,
      coverUrl: task.track.coverUrl,
      bvid: task.track.bvid,
      aid: task.track.aid,
      cid: task.track.cid,
      durationMs: task.track.durationMs,
      preferredStreamId: task.streamId,
      preferredSource: stream.source,
      preferredQualityLabel: stream.qualityLabel,
      localPath: savePath,
    );
    await ref.read(localLibraryControllerProvider.notifier).addLocalTrack(stored);
  }
}

final downloadControllerProvider =
    NotifierProvider<DownloadController, List<DownloadTask>>(
      DownloadController.new,
    );
