import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/constants/bilibili_constants.dart';
import '../application/playback_coordinator.dart';
import '../domain/playback_item.dart';
import '../domain/player_state.dart';

/// 下载远程缩略图字节（非收藏夹曲目用临时文件展示后即清理，不保留本地缓存）。
typedef ArtworkFetcher = Future<List<int>?> Function(
  Uri uri,
  Map<String, String> headers,
);

/// 获取用于存放临时缩略图的目录。
typedef TempDirectoryProvider = Future<Directory> Function();

/// audio_service 处理器：把系统媒体控制（Android 通知栏 / 锁屏、
/// Linux MPRIS、Windows SMTC）与 [PlaybackCoordinator] 连接起来。
///
/// 只在媒体项、队列或播放状态发生实质变化时发布更新，播放中的进度由系统
/// 根据 `updatePosition` / `speed` / `updateTime` 外推，避免每次位置回调都
/// 重建通知导致下拉媒体卡片与灵动胶囊抖动。
class MusplayAudioHandler extends BaseAudioHandler {
  MusplayAudioHandler(
    this._coordinator, {
    ArtworkFetcher? fetchArtwork,
    TempDirectoryProvider? tempDirectoryProvider,
  }) : _fetchArtwork = fetchArtwork ?? _defaultFetchArtwork,
       _tempDirectoryProvider =
           tempDirectoryProvider ?? getTemporaryDirectory {
    _publish(_coordinator.state, force: true);
    _subscription = _coordinator.stateStream.listen((state) => _publish(state));
  }

  final PlaybackCoordinator _coordinator;
  final ArtworkFetcher _fetchArtwork;
  final TempDirectoryProvider _tempDirectoryProvider;
  StreamSubscription<PlayerState>? _subscription;

  List<PlaybackItem> _lastQueueItems = const [];
  PlaybackItem? _lastCurrentItem;
  PlaybackState? _lastPlaybackState;
  int _artworkGeneration = 0;
  int _artworkFileCounter = 0;
  bool _disposed = false;
  final Set<String> _tempArtworkPaths = {};
  final Map<String, Timer> _tempArtworkTimers = {};

  static Future<List<int>?> _defaultFetchArtwork(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final client = HttpClient();
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 10));
      for (final entry in headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(
        const Duration(seconds: 10),
      )) {
        bytes.addAll(chunk);
        if (bytes.length > 5 * 1024 * 1024) return null;
      }
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> play() => _coordinator.play();

  @override
  Future<void> pause() => _coordinator.pause();

  @override
  Future<void> stop() => _coordinator.stop();

  @override
  Future<void> seek(Duration position) => _coordinator.seek(position);

  @override
  Future<void> skipToNext() => _coordinator.next();

  @override
  Future<void> skipToPrevious() => _coordinator.previous();

  @override
  Future<void> skipToQueueItem(int index) => _coordinator.playAt(index);

  @override
  Future<void> removeQueueItemAt(int index) => _coordinator.removeAt(index);

  @override
  Future<void> setSpeed(double speed) => _coordinator.setSpeed(speed);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _coordinator.setRepeatMode(switch (repeatMode) {
      AudioServiceRepeatMode.none => PlaybackRepeatMode.off,
      AudioServiceRepeatMode.one => PlaybackRepeatMode.one,
      AudioServiceRepeatMode.all => PlaybackRepeatMode.all,
      AudioServiceRepeatMode.group => PlaybackRepeatMode.all,
    });
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    _coordinator.setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  void _publish(PlayerState state, {bool force = false}) {
    if (force || !_sameQueue(state.queue, _lastQueueItems)) {
      _lastQueueItems = List.unmodifiable(state.queue);
      queue.add([for (final item in state.queue) _toMediaItem(item)]);
    }

    final current = state.currentItem;
    if (force || !identical(current, _lastCurrentItem)) {
      _lastCurrentItem = current;
      mediaItem.add(current == null ? null : _toMediaItem(current));
      if (current == null) {
        _cancelArtwork();
      } else {
        _scheduleArtwork(current);
      }
    }

    final hasItem = state.currentItem != null;
    final controls = <MediaControl>[
      // 下拉媒体卡片 / 灵动胶囊只保留上一首、播放暂停、下一首三个按钮，
      // 不额外暴露停止操作。
      if (hasItem) MediaControl.skipToPrevious,
      state.isPlaying ? MediaControl.pause : MediaControl.play,
      if (hasItem) MediaControl.skipToNext,
    ];
    final compactIndices = <int>[
      0,
      if (controls.length > 1) 1,
      if (controls.length > 2) 2,
    ];
    final next = PlaybackState(
      controls: controls,
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: compactIndices,
      processingState: switch (state.status) {
        PlayerStatus.idle => AudioProcessingState.idle,
        PlayerStatus.loading => AudioProcessingState.loading,
        PlayerStatus.buffering => AudioProcessingState.buffering,
        PlayerStatus.playing ||
        PlayerStatus.paused => AudioProcessingState.ready,
        PlayerStatus.completed => AudioProcessingState.completed,
        PlayerStatus.error => AudioProcessingState.error,
      },
      playing: state.isPlaying,
      updatePosition: state.position,
      bufferedPosition: state.buffered,
      speed: state.speed,
      queueIndex: state.currentIndex >= 0 ? state.currentIndex : null,
      repeatMode: switch (state.repeatMode) {
        PlaybackRepeatMode.off => AudioServiceRepeatMode.none,
        PlaybackRepeatMode.one => AudioServiceRepeatMode.one,
        PlaybackRepeatMode.all => AudioServiceRepeatMode.all,
      },
      shuffleMode: state.shuffle
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
      errorMessage: state.errorMessage,
    );

    if (force || _shouldPublishPlaybackState(next)) {
      _lastPlaybackState = next;
      playbackState.add(next);
    }
  }

  bool _shouldPublishPlaybackState(PlaybackState next) {
    final previous = _lastPlaybackState;
    if (previous == null) return true;
    final structuralChange =
        previous.processingState != next.processingState ||
        previous.playing != next.playing ||
        !listEquals(previous.controls, next.controls) ||
        !listEquals(
          previous.androidCompactActionIndices,
          next.androidCompactActionIndices,
        ) ||
        !setEquals(previous.systemActions, next.systemActions) ||
        previous.queueIndex != next.queueIndex ||
        previous.repeatMode != next.repeatMode ||
        previous.shuffleMode != next.shuffleMode ||
        previous.speed != next.speed ||
        previous.errorMessage != next.errorMessage;
    if (structuralChange) return true;

    // 播放中位置由系统按 updateTime 外推；只有出现明显跳变（seek / 循环重播）
    // 才需要立即同步。暂停时任何位置变化都来自 seek。
    if (previous.playing &&
        previous.processingState == AudioProcessingState.ready) {
      final drift = (next.updatePosition - previous.position).abs();
      return drift > const Duration(milliseconds: 800);
    }
    return next.updatePosition != previous.updatePosition;
  }

  bool _sameQueue(List<PlaybackItem> next, List<PlaybackItem> previous) {
    if (next.length != previous.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (!identical(next[i], previous[i])) return false;
    }
    return true;
  }

  void _cancelArtwork() {
    _artworkGeneration++;
  }

  /// 非收藏夹曲目不使用 audio_service 的远程封面磁盘缓存：
  /// 下载到临时文件供通知 / 系统媒体控件显示，随后清理，仅保留当前所需的最短时间。
  void _scheduleArtwork(PlaybackItem item) {
    final generation = ++_artworkGeneration;
    if (_disposed) return;
    final localCover = item.coverPath;
    final hasLocalCover =
        localCover != null &&
        localCover.isNotEmpty &&
        File(localCover).existsSync();
    if (hasLocalCover || item.favoriteFolderId != null || item.coverUrl.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(item.coverUrl);
    if (uri == null) return;
    unawaited(_loadEphemeralArtwork(item, uri, generation));
  }

  Future<void> _loadEphemeralArtwork(
    PlaybackItem item,
    Uri uri,
    int generation,
  ) async {
    final bytes = await _fetchArtwork(uri, BilibiliConstants.streamHeaders);
    if (_disposed ||
        generation != _artworkGeneration ||
        bytes == null ||
        bytes.isEmpty) {
      return;
    }
    try {
      final directory = await _tempDirectoryProvider();
      if (_disposed || generation != _artworkGeneration) return;
      final path =
          '${directory.path}${Platform.pathSeparator}'
          'musplay_cover_${_artworkFileCounter++}.img';
      final file = File(path);
      await file.writeAsBytes(bytes, flush: true);
      if (_disposed || generation != _artworkGeneration) {
        _deleteTempArtworkFile(path);
        return;
      }
      if (!identical(_coordinator.state.currentItem, item)) {
        _deleteTempArtworkFile(path);
        return;
      }
      _tempArtworkPaths.add(path);
      mediaItem.add(_toMediaItem(item, resolvedArtPath: path));
      _scheduleTempArtworkCleanup(path);
    } catch (_) {
      // 封面加载失败不影响播放与通知
    }
  }

  void _scheduleTempArtworkCleanup(String path) {
    _tempArtworkTimers.remove(path)?.cancel();
    _tempArtworkTimers[path] = Timer(const Duration(seconds: 10), () {
      _tempArtworkTimers.remove(path);
      _deleteTempArtworkFile(path);
    });
  }

  void _deleteTempArtworkFile(String path) {
    _tempArtworkPaths.remove(path);
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // 忽略临时文件清理失败
    }
  }

  void _cleanupTempArtwork() {
    for (final timer in _tempArtworkTimers.values) {
      timer.cancel();
    }
    _tempArtworkTimers.clear();
    for (final path in List<String>.of(_tempArtworkPaths)) {
      _deleteTempArtworkFile(path);
    }
  }

  MediaItem _toMediaItem(PlaybackItem item, {String? resolvedArtPath}) {
    // 多 P 视频在媒体卡片标注当前分 P：标题附「P2 分P标题」，副标题附「P2/N」。
    final pageNo = item.pageNo;
    final isMultiPage = pageNo != null && (item.pageCount ?? 0) > 1;
    final pageTitle = item.pageTitle;
    final displayTitle = isMultiPage
        ? (pageTitle == null || pageTitle.isEmpty
              ? '${item.title} P$pageNo'
              : '${item.title} P$pageNo $pageTitle')
        : item.title;
    final authorPrefix = item.author.isEmpty ? '未知 UP 主' : item.author;
    final displaySubtitle = isMultiPage
        ? '$authorPrefix · P$pageNo/${item.pageCount}'
        : authorPrefix;
    final localCover = item.coverPath;
    final hasLocalCover =
        localCover != null &&
        localCover.isNotEmpty &&
        File(localCover).existsSync();
    // 收藏夹曲目允许 audio_service 直接缓存远程封面；非收藏夹曲目由
    // [_loadEphemeralArtwork] 下载到临时文件，不写入持久缩略图缓存。
    final favoriteRemoteUri =
        item.favoriteFolderId != null && item.coverUrl.isNotEmpty
        ? Uri.tryParse(item.coverUrl)
        : null;
    final artUri = hasLocalCover
        ? Uri.file(localCover)
        : resolvedArtPath != null
        ? Uri.file(resolvedArtPath)
        : favoriteRemoteUri;
    final artHeaders =
        hasLocalCover || resolvedArtPath != null || favoriteRemoteUri == null
        ? null
        : BilibiliConstants.streamHeaders;
    return MediaItem(
      id: item.id,
      title: displayTitle,
      artist: displaySubtitle,
      duration: item.duration,
      artUri: artUri,
      artHeaders: artHeaders,
      displayTitle: displayTitle,
      displaySubtitle: displaySubtitle,
      extras: {'bvid': item.bvid, 'aid': item.aid, 'cid': item.cid},
    );
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _artworkGeneration++;
    _cleanupTempArtwork();
    await _subscription?.cancel();
  }
}
