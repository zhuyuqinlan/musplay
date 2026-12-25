import 'dart:async';
import 'dart:math';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/network_toast.dart';
import '../../../data/models/audio_stream.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_item.dart';
import '../domain/playback_queue_store.dart';
import '../domain/player_state.dart';

/// 根据队列项解析当前可用的音频流；[forceRefresh] 为 true 时忽略缓存。
typedef AudioStreamResolver = Future<AudioStream?> Function(
  PlaybackItem item, {
  bool forceRefresh,
});

/// 播放协调器：持有播放队列、模式、当前曲目与引擎状态。
///
/// 纯 Dart 实现，不依赖 Flutter 或平台插件，便于用 FakeAudioEngine 单元测试。
class PlaybackCoordinator {
  PlaybackCoordinator({
    required this.engine,
    required this.resolveStream,
    this.queueStore,
    this.engineInitError,
    this.onTrackStarted,
    this.loadTimeout = const Duration(seconds: 10),
    this.bufferingTimeout = const Duration(seconds: 10),
    this.resolveStreamTimeout = const Duration(seconds: 10),
    this.retryDelay = const Duration(milliseconds: 600),
    this.maxLoadAttempts = 3,
    this.maxRecoveryAttempts = 3,
    Random? random,
  }) : _random = random ?? Random() {
    _engineState = engine.state;
    _engineSub = engine.stateStream.listen(_onEngineState);
    _restoreQueue();
  }

  final AudioEngine engine;
  final AudioStreamResolver resolveStream;

  /// 播放队列持久化（启动时恢复上次关闭时的播放列表）。
  final PlaybackQueueStore? queueStore;
  final String? engineInitError;
  final void Function(PlaybackItem item)? onTrackStarted;

  /// 单次音频流加载超时时间，避免网络卡死时一直停留在加载中。
  final Duration loadTimeout;

  /// 播放中缓冲超时时间：断网或弱网导致长时间停留在 buffering 时判定失败并恢复/报错。
  final Duration bufferingTimeout;

  /// 解析音频流（含详情 cid 补全、WBI、playurl 请求）的整体超时时间。
  final Duration resolveStreamTimeout;

  /// 自动重试的基础退避时长（第 n 次重试等待 n * retryDelay）。
  final Duration retryDelay;

  /// 单次曲目加载最多尝试次数（包含首次尝试）。
  final int maxLoadAttempts;

  /// 播放中运行时错误最多自动恢复尝试次数（包含首次恢复）。
  final int maxRecoveryAttempts;
  final Random _random;
  late final StreamSubscription<AudioEngineState> _engineSub;
  Timer? _bufferingWatchdog;
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();

  final List<PlaybackItem> _items = [];
  List<int> _order = [];
  int _orderPosition = 0;
  int _currentIndex = -1;
  bool _shuffle = false;
  PlaybackRepeatMode _repeatMode = PlaybackRepeatMode.off;
  PlayerStatus _status = PlayerStatus.idle;
  String? _errorMessage;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  AudioEngineState _engineState = const AudioEngineState();

  int _loadGeneration = 0;
  int _consecutiveFailures = 0;
  bool _loading = false;
  bool _recovering = false;
  bool _handlingCompletion = false;
  bool _disposed = false;

  PlayerState get state => _buildState();

  Stream<PlayerState> get stateStream => _stateController.stream;

  PlaybackItem? get currentItem =>
      (_currentIndex >= 0 && _currentIndex < _items.length)
      ? _items[_currentIndex]
      : null;

  PlayerState _buildState() => PlayerState(
    queue: List.unmodifiable(_items),
    currentIndex: _currentIndex,
    currentItem: currentItem,
    status: _status,
    isPlaying:
        _status == PlayerStatus.playing || _status == PlayerStatus.buffering,
    position: _position,
    duration: _duration,
    buffered: _buffered,
    volume: _engineState.volume,
    speed: _engineState.speed,
    shuffle: _shuffle,
    repeatMode: _repeatMode,
    errorMessage: _errorMessage,
  );

  void _emit() {
    if (!_disposed) _stateController.add(_buildState());
  }

  /// 从本地存储恢复上次播放队列；不自动加载或播放，等待用户操作。
  void _restoreQueue() {
    final snapshot = queueStore?.load();
    if (snapshot == null || snapshot.items.isEmpty) return;
    _items
      ..clear()
      ..addAll(snapshot.items);
    _currentIndex = snapshot.currentIndex.clamp(0, _items.length - 1);
    _shuffle = snapshot.shuffle;
    _repeatMode = snapshot.repeatMode;
    _rebuildOrder();
    _duration = _items[_currentIndex].duration;
    _position = Duration.zero;
    _status = PlayerStatus.idle;
  }

  Future<void> _persistQueue() async {
    final store = queueStore;
    if (store == null) return;
    try {
      if (_items.isEmpty) {
        await store.clear();
        return;
      }
      await store.save(
        PlaybackQueueSnapshot(
          items: List.unmodifiable(_items),
          currentIndex: _currentIndex,
          shuffle: _shuffle,
          repeatMode: _repeatMode,
        ),
      );
    } catch (_) {
      // 忽略队列持久化失败
    }
  }

  // ---------------------------------------------------------------------------
  // 队列与播放控制
  // ---------------------------------------------------------------------------

  /// 用单个曲目替换队列并立即播放。
  Future<void> playItem(PlaybackItem item) => playQueue([item]);

  /// 最近一次切换失败时保留下来的当前曲目：失败原因（非空表示未切换成功）。
  String? lastSwitchFailureMessage;

  /// 兼容旧调用方字段：true 表示本次请求失败但仍保留了原曲目。
  bool get lastPlaybackRolledBack => lastSwitchFailureMessage != null;

  /// 用一组曲目替换队列并从 [startIndex] 开始播放（延迟提交：加载成功后才切过去）。
  Future<void> playQueue(List<PlaybackItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) return;
    final targetIndex = startIndex.clamp(0, items.length - 1);
    await _switchTrack(
      targetItem: items[targetIndex],
      commit: () {
        _items
          ..clear()
          ..addAll(items);
        _currentIndex = targetIndex;
        _rebuildOrder();
      },
    );
  }

  /// 切换曲目到 [targetItem]（先解析 / 缓冲新曲，确认可播后才切换 `currentItem` 与状态）。
  ///
  /// 主流音乐播放器逻辑：
  /// - 音频流解析阶段：旧曲保持播放/显示，`currentItem` 不变；解析失败直接报错并保留旧曲。
  /// - 引擎加载阶段：加载成功后立即提交新队列与索引并播放；
  ///   加载失败时恢复原曲目（本地原曲直接本地恢复），返回原播放状态。
  Future<void> _switchTrack({
    required PlaybackItem targetItem,
    required void Function() commit,
  }) async {
    lastSwitchFailureMessage = null;
    // 若队列尚无曲目（首次播放），或当前处于空闲/错误态（没有正在播的歌可保留），直接正常加载流程。
    final previousItem = currentItem;
    final hasActivePlayback =
        _status == PlayerStatus.playing ||
        _status == PlayerStatus.paused ||
        _status == PlayerStatus.buffering ||
        _status == PlayerStatus.loading;
    if (previousItem == null || !hasActivePlayback || engineInitError != null) {
      commit();
      _consecutiveFailures = 0;
      _rebuildOrder();
      await _persistQueue();
      await _loadCurrent();
      return;
    }

    final generation = ++_loadGeneration;
    // 记录切歌前原曲进度（旧曲若继续播则取最新进度）。
    final resumePosition = _position;
    final wasPlaying =
        _status == PlayerStatus.playing ||
        (_status == PlayerStatus.buffering && engine.state.playing);

    // 阶段 1：只解析音频流，不碰引擎、不改 currentItem、不改队列、不改播放状态。
    AudioStream? stream;
    Object? lastError;
    try {
      final future = resolveStream(targetItem, forceRefresh: false);
      stream = resolveStreamTimeout > Duration.zero
          ? await future.timeout(
              resolveStreamTimeout,
              onTimeout: () => throw const BilibiliOfflineException(
                '音频地址解析超时（10秒），请检查网络后重试',
                isTimeout: true,
              ),
            )
          : await future;
    } catch (error) {
      lastError = error;
    }
    if (generation != _loadGeneration || _disposed) return;
    if (stream != null && stream.candidates.isEmpty) stream = null;

    // 解析阶段失败：旧曲完全未被打断，直接提示失败原因并结束。
    if (stream == null) {
      final msg = _friendlyError(lastError);
      lastSwitchFailureMessage = msg;
      if (lastError is BilibiliNetworkException) {
        reportNetworkOffline(
          lastError is BilibiliOfflineException
              ? lastError
              : const BilibiliOfflineException(
                  BilibiliOfflineException.offlineMessage,
                ),
        );
      } else {
        reportActionMessage(msg);
      }
      return;
    }

    // 阶段 2：引擎加载新流。不提前修改 _currentIndex，UI 仍显示旧曲直到加载成功。
    _loading = true;
    _cancelBufferingWatchdog();
    try {
      final loaded = await _tryCandidates(
        stream,
        generation: generation,
        autoPlay: true,
        onError: (error) => lastError = error,
      );
      if (generation != _loadGeneration || _disposed) return;
      _loading = false;
      if (loaded) {
        // 缓冲成功，正式切换当前曲目、队列与索引。
        commit();
        _consecutiveFailures = 0;
        _errorMessage = null;
        _position = Duration.zero;
        _buffered = engine.state.buffered;
        _duration = engine.state.duration > Duration.zero
            ? engine.state.duration
            : targetItem.duration;
        _status = engine.state.status == AudioEngineStatus.ready
            ? PlayerStatus.playing
            : PlayerStatus.buffering;
        onTrackStarted?.call(targetItem);
        if (_status == PlayerStatus.buffering) {
          _armBufferingWatchdog(generation);
        }
        await _persistQueue();
        _emit();
        return;
      }
    } finally {
      if (generation == _loadGeneration) _loading = false;
    }

    // 引擎加载失败：恢复原曲目播放现场，并提示新歌失败原因。
    if (generation != _loadGeneration || _disposed) return;
    await _resumePreviousItem(
      previousItem,
      position: resumePosition,
      shouldPlay: wasPlaying,
      generation: generation,
    );
    if (!_disposed && generation == _loadGeneration) {
      final msg = '无法播放该歌曲：${_friendlyError(lastError)}';
      lastSwitchFailureMessage = msg;
      reportActionMessage(msg);
    }
  }

  /// 恢复原曲目播放（用于新曲引擎加载失败后的兜底）。
  Future<void> _resumePreviousItem(
    PlaybackItem item, {
    required Duration position,
    required bool shouldPlay,
    required int generation,
  }) async {
    _loading = true;
    _status = PlayerStatus.loading;
    _errorMessage = null;
    _position = position;
    _duration = item.duration;
    _emit();

    final result = await _loadWithRetries(
      item,
      startPosition: position,
      generation: generation,
      autoPlay: shouldPlay,
      maxAttempts: 1,
      alwaysRefresh: false,
    );
    if (_disposed || generation != _loadGeneration) return;
    _loading = false;
    if (result.ok) {
      if (!shouldPlay) {
        try {
          await engine.pause();
        } catch (_) {}
      }
      _status = shouldPlay ? PlayerStatus.playing : PlayerStatus.paused;
      _errorMessage = null;
      _emit();
      return;
    }
    // 原曲也恢复失败（例如原为在线歌曲且已断网）：进入错误态并保留提示。
    _setError(_friendlyError(result.error));
  }

  /// 加入队列；返回 false 表示曲目已在队列中且无需调整。
  ///
  /// [playNext] 为 true 时将曲目放在当前曲目之后（若已在队列中会先移动到该位置）。
  Future<bool> addToQueue(PlaybackItem item, {bool playNext = false}) async {
    final existingIndex = _items.indexWhere(
      (existing) => existing.id == item.id,
    );
    if (existingIndex >= 0) {
      if (!playNext || existingIndex == _currentIndex) return false;
      final removedOrderPos = _shuffle ? _order.indexOf(existingIndex) : -1;
      _items.removeAt(existingIndex);
      if (existingIndex < _currentIndex) _currentIndex--;
      if (_shuffle) {
        _order.removeWhere((index) => index == existingIndex);
        for (var i = 0; i < _order.length; i++) {
          if (_order[i] > existingIndex) _order[i]--;
        }
        if (removedOrderPos >= 0 && removedOrderPos < _orderPosition) {
          _orderPosition--;
        }
      }
    }
    if (_items.isEmpty || _currentIndex < 0) {
      _items.add(item);
      _currentIndex = 0;
      _rebuildOrder();
      await _persistQueue();
      _emit();
      await _loadCurrent();
      return true;
    }
    final insertIndex = playNext ? _currentIndex + 1 : _items.length;
    _items.insert(insertIndex, item);
    if (insertIndex <= _currentIndex) _currentIndex++;
    if (_shuffle) {
      for (var i = 0; i < _order.length; i++) {
        if (_order[i] >= insertIndex) _order[i]++;
      }
      if (playNext) {
        final orderPos = (_orderPosition + 1).clamp(0, _order.length);
        _order.insert(orderPos, insertIndex);
      } else {
        _order.add(insertIndex);
      }
    } else {
      _rebuildOrder();
    }
    await _persistQueue();
    _emit();
    return true;
  }

  /// 批量加入队列，保持 [items] 顺序；返回是否有新增。
  ///
  /// 已存在的相同 id 项会先移除再按顺序重新插入，避免逐条 playNext 时
  /// 多 P 分 P 顺序被打乱（每条都插到当前曲目后会互相覆盖次序）。
  /// [playNext] 为 true 时整组插到当前曲目之后，否则追加到队尾。
  /// 队列为空时整组入队并从 [startIndex] 开始播放。
  Future<bool> addQueueItems(
    List<PlaybackItem> items, {
    bool playNext = false,
    int startIndex = 0,
  }) async {
    if (items.isEmpty) return false;
    final ids = items.map((item) => item.id).toSet();
    // 先移除组内已在队列中的项（含当前曲目，移除后按新组重放）。
    for (var index = _items.length - 1; index >= 0; index--) {
      if (ids.contains(_items[index].id)) {
        await removeAt(index);
      }
    }
    if (_items.isEmpty || _currentIndex < 0) {
      _items.addAll(items);
      _currentIndex = startIndex.clamp(0, items.length - 1);
      _consecutiveFailures = 0;
      _rebuildOrder();
      await _persistQueue();
      _emit();
      await _loadCurrent();
      return true;
    }
    final insertIndex = playNext ? _currentIndex + 1 : _items.length;
    _items.insertAll(insertIndex, items);
    if (insertIndex <= _currentIndex) _currentIndex += items.length;
    _rebuildOrder();
    await _persistQueue();
    _emit();
    return true;
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _items.length) return;
    final wasCurrent = index == _currentIndex;
    final wasPlaying = state.isPlaying;
    final removedOrderPos = _shuffle ? _order.indexOf(index) : -1;
    _items.removeAt(index);
    if (_items.isEmpty) {
      _currentIndex = -1;
      _order = [];
      _orderPosition = 0;
      _loadGeneration++;
      _loading = false;
      await _stopEngineOnly();
      _status = PlayerStatus.idle;
      _errorMessage = null;
      _position = Duration.zero;
      _duration = Duration.zero;
      _buffered = Duration.zero;
      await _persistQueue();
      _emit();
      return;
    }
    if (_shuffle) {
      _order.removeWhere((value) => value == index);
      for (var i = 0; i < _order.length; i++) {
        if (_order[i] > index) _order[i]--;
      }
      if (wasCurrent) {
        _orderPosition = removedOrderPos >= 0
            ? removedOrderPos.clamp(0, _order.length - 1)
            : 0;
        _currentIndex = _order[_orderPosition];
        await _persistQueue();
        await _loadCurrent(autoPlay: wasPlaying);
        return;
      }
      if (index < _currentIndex) _currentIndex--;
      if (removedOrderPos >= 0 && removedOrderPos < _orderPosition) {
        _orderPosition--;
      }
      await _persistQueue();
      _emit();
      return;
    }
    if (wasCurrent) {
      _currentIndex = index.clamp(0, _items.length - 1);
      _rebuildOrder();
      await _persistQueue();
      await _loadCurrent(autoPlay: wasPlaying);
      return;
    }
    if (index < _currentIndex) _currentIndex--;
    _rebuildOrder();
    await _persistQueue();
    _emit();
  }

  Future<void> clearQueue() async {
    _items.clear();
    _order = [];
    _orderPosition = 0;
    _currentIndex = -1;
    _loadGeneration++;
    _loading = false;
    await _stopEngineOnly();
    _status = PlayerStatus.idle;
    _errorMessage = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    await _persistQueue();
    _emit();
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _items.length) return;
    final targetItem = _items[index];
    await _switchTrack(
      targetItem: targetItem,
      commit: () {
        _currentIndex = index;
      },
    );
  }

  Future<void> next() async {
    if (_items.isEmpty) return;
    final nextIndex = _nextIndex(auto: false);
    if (nextIndex < 0) return;
    final targetItem = _items[nextIndex];
    await _switchTrack(
      targetItem: targetItem,
      commit: () {
        _currentIndex = nextIndex;
        _orderPosition = _order.indexOf(nextIndex);
      },
    );
  }

  Future<void> previous() async {
    if (_items.isEmpty) return;
    final previousIndex = _previousIndex();
    if (previousIndex < 0) {
      await seek(Duration.zero);
      return;
    }
    final targetItem = _items[previousIndex];
    await _switchTrack(
      targetItem: targetItem,
      commit: () {
        _currentIndex = previousIndex;
        _orderPosition = _order.indexOf(previousIndex);
      },
    );
  }

  Future<void> togglePlayPause() async {
    if (currentItem == null) return;
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    final item = currentItem;
    if (item == null) return;
    if (_status == PlayerStatus.error || _status == PlayerStatus.idle) {
      _consecutiveFailures = 0;
      await _loadCurrent();
      return;
    }
    if (_status == PlayerStatus.completed) {
      _position = Duration.zero;
      _consecutiveFailures = 0;
      _emit();
      // 重新加载曲目以重置引擎状态，避免部分后端在完成后保持 completed
      // 导致无法重新开始播放。
      await _loadCurrent(startPosition: Duration.zero);
      return;
    }
    try {
      await engine.play();
    } catch (error) {
      _setError(_friendlyError(error));
    }
  }

  Future<void> pause() async {
    _cancelBufferingWatchdog();
    try {
      await engine.pause();
    } catch (_) {
      // 引擎暂停失败不阻塞状态更新
    }
  }

  Future<void> stop() async {
    _cancelBufferingWatchdog();
    _loadGeneration++;
    _loading = false;
    await _stopEngineOnly();
    _status = PlayerStatus.idle;
    _position = Duration.zero;
    _buffered = Duration.zero;
    _emit();
  }

  Future<void> seek(Duration position) async {
    if (currentItem == null) return;
    final total = _duration > Duration.zero
        ? _duration
        : (currentItem?.duration ?? Duration.zero);
    var target = position;
    if (target < Duration.zero) target = Duration.zero;
    if (total > Duration.zero && target > total) target = total;
    _position = target;
    _emit();
    try {
      await engine.seek(target);
    } catch (_) {
      // 忽略 seek 失败，下一次引擎状态会同步真实位置
    }
  }

  Future<void> setVolume(double volume) async {
    final target = volume.clamp(0.0, 1.0).toDouble();
    try {
      await engine.setVolume(target);
      _engineState = engine.state;
      _emit();
    } catch (_) {
      // 忽略音量设置失败
    }
  }

  Future<void> setSpeed(double speed) async {
    final target = speed.clamp(0.5, 3.0).toDouble();
    try {
      await engine.setSpeed(target);
      _engineState = engine.state;
      _emit();
    } catch (_) {
      // 忽略倍速设置失败
    }
  }

  void setRepeatMode(PlaybackRepeatMode mode) {
    if (_repeatMode == mode) return;
    _repeatMode = mode;
    unawaited(_persistQueue());
    _emit();
  }

  void setShuffle(bool enabled) {
    if (_shuffle == enabled) return;
    _shuffle = enabled;
    _rebuildOrder();
    unawaited(_persistQueue());
    _emit();
  }

  /// 重试当前曲目（从头播放）。
  Future<void> retry() async {
    if (currentItem == null) return;
    _consecutiveFailures = 0;
    await _loadCurrent();
  }

  // ---------------------------------------------------------------------------
  // 加载与失败恢复
  // ---------------------------------------------------------------------------

  Future<void> _loadCurrent({
    Duration? startPosition,
    bool autoPlay = true,
  }) async {
    // 不读取持久化的上次进度；[startPosition] 仅用于本次会话内的
    // 运行时错误恢复（保持现场续播），常规播放 / 重试都从头开始。
    final item = currentItem;
    if (item == null) return;
    onTrackStarted?.call(item);
    final generation = ++_loadGeneration;
    _cancelBufferingWatchdog();
    _loading = true;
    _status = PlayerStatus.loading;
    _errorMessage = null;
    _position = startPosition ?? Duration.zero;
    _duration = item.duration;
    _buffered = Duration.zero;
    _emit();

    if (engineInitError != null) {
      _loading = false;
      _setError(engineInitError!);
      return;
    }

    final result = await _loadWithRetries(
      item,
      startPosition: startPosition,
      generation: generation,
      autoPlay: autoPlay,
      maxAttempts: maxLoadAttempts,
      alwaysRefresh: false,
    );
    if (generation != _loadGeneration) return;
    _loading = false;
    if (result.ok) {
      _consecutiveFailures = 0;
      _syncFromEngine();
      return;
    }
    await _handlePlaybackFailure(error: result.error);
  }

  /// 解析音频流并尝试加载；首次失败时立即强制刷新一次，随后按退避重试。
  Future<({bool ok, Object? error})> _loadWithRetries(
    PlaybackItem item, {
    Duration? startPosition,
    required int generation,
    required bool autoPlay,
    required int maxAttempts,
    required bool alwaysRefresh,
  }) async {
    final attempts = maxAttempts < 1 ? 1 : maxAttempts;
    Object? lastError;
    var streamResolveFailed = false;
    var streamResolveOffline = false;

    Future<bool> tryOnce(bool forceRefresh) async {
      streamResolveFailed = false;
      streamResolveOffline = false;
      AudioStream? stream;
      try {
        final future = resolveStream(item, forceRefresh: forceRefresh);
        stream = resolveStreamTimeout > Duration.zero
            ? await future.timeout(
                resolveStreamTimeout,
                onTimeout: () => throw const BilibiliOfflineException(
                  '音频地址解析超时（10秒），请检查网络后重试',
                  isTimeout: true,
                ),
              )
            : await future;
      } catch (error) {
        lastError = error;
        streamResolveFailed = true;
        streamResolveOffline = error is BilibiliOfflineException;
      }
      if (generation != _loadGeneration) return false;
      if (stream == null) return false;
      final ok = await _tryCandidates(
        stream,
        startPosition: startPosition,
        generation: generation,
        autoPlay: autoPlay,
        onError: (error) => lastError = error,
      );
      return ok;
    }

    for (var attempt = 1; attempt <= attempts; attempt++) {
      if (generation != _loadGeneration) {
        return (ok: false, error: lastError);
      }
      if (attempt > 1) {
        final active = await _waitBeforeRetry(attempt - 1, generation);
        if (!active) return (ok: false, error: lastError);
      }
      final forceRefresh = alwaysRefresh || attempt > 1;
      if (await tryOnce(forceRefresh)) {
        return (ok: true, error: null);
      }
      if (generation != _loadGeneration ||
          (streamResolveFailed && streamResolveOffline)) {
        // 音频流接口解析断网 / 超时：立即结束加载给出提示，不再多轮重试。
        return (ok: false, error: lastError);
      }
      if (attempt == 1 && !forceRefresh) {
        if (await tryOnce(true)) {
          return (ok: true, error: null);
        }
        if (generation != _loadGeneration ||
            (streamResolveFailed && streamResolveOffline)) {
          return (ok: false, error: lastError);
        }
      }
    }
    return (ok: false, error: lastError);
  }

  Future<bool> _waitBeforeRetry(int retryIndex, int generation) async {
    if (retryDelay > Duration.zero) {
      await Future<void>.delayed(retryDelay * retryIndex);
    }
    return !_disposed && generation == _loadGeneration;
  }

  Future<bool> _tryCandidates(
    AudioStream stream, {
    Duration? startPosition,
    required int generation,
    required bool autoPlay,
    void Function(Object error)? onError,
  }) async {
    final isLocal =
        stream.baseUrl.startsWith('file:') ||
        !stream.baseUrl.startsWith('http');
    for (final url in stream.candidates) {
      if (generation != _loadGeneration) return false;
      try {
        final loadFuture = engine.load(url, headers: stream.headers);
        if (loadTimeout > Duration.zero) {
          await loadFuture.timeout(
            loadTimeout,
            onTimeout: () => throw TimeoutException('音频加载超时'),
          );
        } else {
          await loadFuture;
        }
        if (generation != _loadGeneration) return false;
        if (startPosition != null) {
          await engine.seek(startPosition);
        }
        if (autoPlay) {
          await engine.play();
        }
        // 如果 load+play 后引擎仍处于 buffering（尚未 ready），启动缓冲看门狗。
        if (!isLocal &&
            (engine.state.status == AudioEngineStatus.buffering ||
                engine.state.status == AudioEngineStatus.loading)) {
          _status = PlayerStatus.buffering;
          _armBufferingWatchdog(generation);
        }
        return true;
      } on TimeoutException {
        onError?.call(
          const BilibiliOfflineException(
            '音频加载超时（10秒），请检查网络后重试',
            isTimeout: true,
          ),
        );
        await _stopEngineOnly();
        // 继续尝试下一个备用 CDN 地址；所有候选都超时后上层直接报错不再空转。
        continue;
      } catch (error) {
        onError?.call(error);
        // 非本地流且疑似网络失败：立即终止候选循环，交由上层决定。
        if (!isLocal && error is BilibiliNetworkException) return false;
      }
    }
    return false;
  }

  void _onEngineState(AudioEngineState next) {
    if (_disposed) return;
    _engineState = next;
    if (_loading) return;

    if (next.status == AudioEngineStatus.error) {
      _cancelBufferingWatchdog();
      if (!_recovering && _status != PlayerStatus.error) {
        unawaited(_recoverFromRuntimeError());
      }
      return;
    }
    if (next.status == AudioEngineStatus.completed) {
      _cancelBufferingWatchdog();
      if (!_handlingCompletion) {
        unawaited(_handleCompleted());
      }
      return;
    }

    _position = next.position;
    _buffered = next.buffered;
    _duration = next.duration > Duration.zero
        ? next.duration
        : (currentItem?.duration ?? Duration.zero);
    _status = _mapStatus(next);
    _errorMessage = next.errorMessage;
    if (next.status == AudioEngineStatus.buffering) {
      // 若已在缓冲看门狗计时中，不重置计时；只有从非缓冲刚进入缓冲才启动。
      if (_bufferingWatchdog == null) _armBufferingWatchdog(_loadGeneration);
    } else {
      _cancelBufferingWatchdog();
    }
    _emit();
  }

  PlayerStatus _mapStatus(AudioEngineState next) {
    return switch (next.status) {
      AudioEngineStatus.idle => PlayerStatus.idle,
      AudioEngineStatus.loading => PlayerStatus.loading,
      AudioEngineStatus.buffering => PlayerStatus.buffering,
      AudioEngineStatus.ready =>
        next.playing ? PlayerStatus.playing : PlayerStatus.paused,
      AudioEngineStatus.completed => PlayerStatus.completed,
      AudioEngineStatus.error => PlayerStatus.error,
    };
  }

  void _syncFromEngine() {
    final next = engine.state;
    _engineState = next;
    if (next.status == AudioEngineStatus.error) {
      _setError(_friendlyError(null));
      return;
    }
    _position = next.position;
    _buffered = next.buffered;
    _duration = next.duration > Duration.zero
        ? next.duration
        : (currentItem?.duration ?? Duration.zero);
    _status = _mapStatus(next);
    _errorMessage = null;
    _emit();
  }

  Future<void> _handleCompleted() async {
    if (_handlingCompletion) return;
    _handlingCompletion = true;
    try {
      final item = currentItem;
      if (_repeatMode == PlaybackRepeatMode.one && item != null) {
        // 重新加载当前曲目而不是仅 seek：部分后端完成后仍停留在 completed
        // 状态，直接 seek + play 无法恢复，重新加载可确保所有平台稳定循环。
        _position = Duration.zero;
        _emit();
        await _loadCurrent(startPosition: Duration.zero);
        return;
      }
      final nextIndex = _nextIndex(auto: true);
      if (nextIndex < 0) {
        _status = PlayerStatus.completed;
        _position = _duration;
        _emit();
        return;
      }
      _currentIndex = nextIndex;
      _orderPosition = _order.indexOf(nextIndex);
      await _persistQueue();
      _emit();
      await _loadCurrent(startPosition: Duration.zero);
    } finally {
      _handlingCompletion = false;
    }
  }

  /// 为播放中的缓冲状态启动超时看门狗（本地文件不启用）。
  void _armBufferingWatchdog(int generation) {
    _bufferingWatchdog?.cancel();
    if (bufferingTimeout <= Duration.zero) return;
    final item = currentItem;
    if (item != null && item.isLocal) return;
    _bufferingWatchdog = Timer(bufferingTimeout, () {
      if (_disposed || generation != _loadGeneration || _loading) return;
      // 已非缓冲状态则忽略。
      if (_status != PlayerStatus.buffering &&
          _status != PlayerStatus.loading) {
        return;
      }
      // 播放中缓冲超时：停止播放并直接报错提示，避免「恢复→再缓冲」无限循环。
      unawaited(() async {
        await _stopEngineOnly();
        if (_disposed || generation != _loadGeneration) return;
        const error = BilibiliOfflineException(
          '播放缓冲超时（10秒），请检查网络后重试',
          isTimeout: true,
        );
        reportNetworkOffline(error);
        _loading = false;
        _setError(error.message);
      }());
    });
  }

  void _cancelBufferingWatchdog() {
    _bufferingWatchdog?.cancel();
    _bufferingWatchdog = null;
  }

  Future<void> _recoverFromRuntimeError() async {
    if (_recovering) return;
    final item = currentItem;
    if (item == null) {
      _setError(_friendlyError(null));
      return;
    }
    _recovering = true;
    final generation = ++_loadGeneration;
    final resumeAt = _position;
    _loading = true;
    _status = PlayerStatus.loading;
    _errorMessage = null;
    _emit();
    try {
      final result = await _loadWithRetries(
        item,
        startPosition: resumeAt,
        generation: generation,
        autoPlay: true,
        maxAttempts: maxRecoveryAttempts,
        alwaysRefresh: true,
      );
      if (generation != _loadGeneration) return;
      _loading = false;
      if (result.ok) {
        _consecutiveFailures = 0;
        _syncFromEngine();
        return;
      }
      await _handlePlaybackFailure(error: result.error);
    } catch (error) {
      if (generation == _loadGeneration) {
        _loading = false;
        await _handlePlaybackFailure(error: error);
      }
    } finally {
      _recovering = false;
    }
  }

  /// 连续失败时尝试自动跳过下一首，连续失败 3 次后停止并提示。
  Future<void> _handlePlaybackFailure({Object? error}) async {
    _consecutiveFailures++;
    final message = _friendlyError(error);
    if (error is BilibiliNetworkException) {
      // 断网 / 网络超时时整队曲目都无法解析在线音频，直接停在当前曲目提示，不连续跳歌。
      reportNetworkOffline(
        error is BilibiliOfflineException
            ? error
            : const BilibiliOfflineException(
                BilibiliOfflineException.offlineMessage,
              ),
      );
      _setError(message);
      return;
    }
    if (_consecutiveFailures >= 3 || _items.length <= 1) {
      _setError(message);
      return;
    }
    final nextIndex = _nextIndex(auto: true);
    if (nextIndex < 0 || nextIndex == _currentIndex) {
      _setError(message);
      return;
    }
    _currentIndex = nextIndex;
    _orderPosition = _order.indexOf(nextIndex);
    await _persistQueue();
    _emit();
    await _loadCurrent(startPosition: Duration.zero);
  }

  void _setError(String message) {
    _loading = false;
    _status = PlayerStatus.error;
    _errorMessage = message;
    _emit();
  }

  String _friendlyError(Object? error) {
    if (error is BilibiliException) return error.message;
    final text = error?.toString() ?? '';
    if (text.contains('Bilibili') ||
        text.contains('登录') ||
        text.contains('权限')) {
      return text;
    }
    return '播放失败，请检查网络连接或音频源是否有效';
  }

  // ---------------------------------------------------------------------------
  // 队列顺序与工具方法
  // ---------------------------------------------------------------------------

  void _rebuildOrder() {
    final count = _items.length;
    if (count == 0) {
      _order = [];
      _orderPosition = 0;
      return;
    }
    if (!_shuffle) {
      _order = List<int>.generate(count, (index) => index);
      _orderPosition = _currentIndex < 0 || _currentIndex >= count
          ? 0
          : _currentIndex;
      return;
    }
    final current = _currentIndex;
    final others = <int>[
      for (var index = 0; index < count; index++)
        if (index != current) index,
    ]..shuffle(_random);
    _order = [if (current >= 0 && current < count) current, ...others];
    _orderPosition = 0;
  }

  int _nextIndex({required bool auto}) {
    if (_items.isEmpty) return -1;
    if (auto && _repeatMode == PlaybackRepeatMode.one) return _currentIndex;
    if (_order.isEmpty) return -1;
    if (_orderPosition + 1 < _order.length) return _order[_orderPosition + 1];
    // 手动下一首在末尾回到第一首；自动续播仍按循环模式决定是否回绕。
    if (_repeatMode == PlaybackRepeatMode.all || !auto) return _order.first;
    return -1;
  }

  int _previousIndex() {
    if (_items.isEmpty || _order.isEmpty) return -1;
    if (_orderPosition > 0) return _order[_orderPosition - 1];
    // 手动上一首在第一首时回到最后一首。
    return _order.last;
  }

  Future<void> _stopEngineOnly() async {
    try {
      await engine.stop();
    } catch (_) {
      // 忽略停止失败
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _cancelBufferingWatchdog();
    await _persistQueue();
    _disposed = true;
    _loadGeneration++;
    await _engineSub.cancel();
    await engine.dispose();
    await _stateController.close();
  }
}
