import 'dart:async';
import 'dart:math';

import '../../../data/models/audio_stream.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_item.dart';
import '../domain/playback_position_store.dart';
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
    this.positionStore,
    this.queueStore,
    this.engineInitError,
    this.onTrackStarted,
    this.loadTimeout = const Duration(seconds: 10),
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
  final PlaybackPositionStore? positionStore;

  /// 播放队列持久化（启动时恢复上次关闭时的播放列表）。
  final PlaybackQueueStore? queueStore;
  final String? engineInitError;
  final void Function(PlaybackItem item)? onTrackStarted;

  /// 单次音频流加载超时时间，避免网络卡死时一直停留在加载中。
  final Duration loadTimeout;

  /// 自动重试的基础退避时长（第 n 次重试等待 n * retryDelay）。
  final Duration retryDelay;

  /// 单次曲目加载最多尝试次数（包含首次尝试）。
  final int maxLoadAttempts;

  /// 播放中运行时错误最多自动恢复尝试次数（包含首次恢复）。
  final int maxRecoveryAttempts;
  final Random _random;
  late final StreamSubscription<AudioEngineState> _engineSub;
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
  Future<void> playItem(PlaybackItem item) async {
    await _saveCurrentPosition();
    _items
      ..clear()
      ..add(item);
    _currentIndex = 0;
    _consecutiveFailures = 0;
    _rebuildOrder();
    await _persistQueue();
    await _loadCurrent();
  }

  /// 用一组曲目替换队列并从 [startIndex] 开始播放。
  Future<void> playQueue(List<PlaybackItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) return;
    await _saveCurrentPosition();
    _items
      ..clear()
      ..addAll(items);
    _currentIndex = startIndex.clamp(0, _items.length - 1);
    _consecutiveFailures = 0;
    _rebuildOrder();
    await _persistQueue();
    await _loadCurrent();
  }

  /// 切换当前曲目的音质偏好并保持播放进度与播放状态。
  Future<void> setPreferredStream(AudioStream stream) async {
    final item = currentItem;
    if (item == null || item.isLocal) return;
    if (item.preferredStreamId == stream.id &&
        item.preferredSource == stream.source &&
        item.preferredQualityLabel == stream.qualityLabel) {
      return;
    }
    final completed = _status == PlayerStatus.completed;
    final resumeAt = completed ? Duration.zero : _position;
    final autoPlay =
        completed || state.isPlaying || _status == PlayerStatus.loading;
    _items[_currentIndex] = item.withPreferredStream(stream);
    _consecutiveFailures = 0;
    await _persistQueue();
    _emit();
    await _loadCurrent(startPosition: resumeAt, autoPlay: autoPlay);
  }

  /// 用解析到的实际音频流更新当前队列项的音质偏好（仅影响队列展示与重试）。
  void _syncResolvedStream(PlaybackItem item, AudioStream stream) {
    if (item.isLocal || item.id != currentItem?.id) return;
    final index = _currentIndex;
    if (index < 0 || index >= _items.length) return;
    final current = _items[index];
    if (current.preferredStreamId == stream.id &&
        current.preferredSource == stream.source &&
        current.preferredQualityLabel == stream.qualityLabel) {
      return;
    }
    _items[index] = current.withPreferredStream(stream);
    unawaited(_persistQueue());
    _emit();
  }

  /// 加入队列；返回 false 表示队列中已存在同一曲目。
  Future<bool> addToQueue(PlaybackItem item, {bool playNext = false}) async {
    if (_items.any((existing) => existing.id == item.id)) return false;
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
    _rebuildOrder();
    await _persistQueue();
    _emit();
    return true;
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _items.length) return;
    final wasCurrent = index == _currentIndex;
    final wasPlaying = state.isPlaying;
    if (wasCurrent) await _saveCurrentPosition();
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
    if (wasCurrent) {
      _currentIndex = index.clamp(0, _items.length - 1);
      _rebuildOrder();
      await _persistQueue();
      await _loadCurrent(autoPlay: wasPlaying);
    } else {
      if (index < _currentIndex) _currentIndex--;
      _rebuildOrder();
      await _persistQueue();
      _emit();
    }
  }

  Future<void> clearQueue() async {
    await _saveCurrentPosition();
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
    await _saveCurrentPosition();
    _currentIndex = index;
    _consecutiveFailures = 0;
    if (_shuffle) {
      final orderIndex = _order.indexOf(index);
      if (orderIndex >= 0) {
        _orderPosition = orderIndex;
      } else {
        _rebuildOrder();
      }
    } else {
      _rebuildOrder();
    }
    await _persistQueue();
    await _loadCurrent();
  }

  Future<void> next() async {
    if (_items.isEmpty) return;
    final nextIndex = _nextIndex(auto: false);
    if (nextIndex < 0) return;
    await _saveCurrentPosition();
    _currentIndex = nextIndex;
    _orderPosition = _order.indexOf(nextIndex);
    _consecutiveFailures = 0;
    await _persistQueue();
    await _loadCurrent();
  }

  Future<void> previous() async {
    if (_items.isEmpty) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final previousIndex = _previousIndex();
    if (previousIndex < 0) {
      await seek(Duration.zero);
      return;
    }
    await _saveCurrentPosition();
    _currentIndex = previousIndex;
    _orderPosition = _order.indexOf(previousIndex);
    _consecutiveFailures = 0;
    await _persistQueue();
    await _loadCurrent();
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
      await _loadCurrent(
        startPosition: _status == PlayerStatus.idle ? null : _position,
      );
      return;
    }
    if (_status == PlayerStatus.completed) {
      _position = Duration.zero;
      _consecutiveFailures = 0;
      await positionStore?.clear(item.id);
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
    await _saveCurrentPosition();
    try {
      await engine.pause();
    } catch (_) {
      // 引擎暂停失败不阻塞状态更新
    }
  }

  Future<void> stop() async {
    await _saveCurrentPosition();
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

  /// 重试当前曲目（保留当前进度）。
  Future<void> retry() async {
    if (currentItem == null) return;
    _consecutiveFailures = 0;
    await _loadCurrent(startPosition: _position);
  }

  // ---------------------------------------------------------------------------
  // 加载与失败恢复
  // ---------------------------------------------------------------------------

  Future<void> _loadCurrent({
    Duration? startPosition,
    bool autoPlay = true,
  }) async {
    final item = currentItem;
    if (item == null) return;
    onTrackStarted?.call(item);
    final generation = ++_loadGeneration;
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

    var resumePosition = startPosition;
    final store = positionStore;
    if (resumePosition == null && store != null) {
      try {
        final saved = await store.load(item.id);
        if (generation != _loadGeneration) return;
        if (saved != null &&
            saved > const Duration(seconds: 5) &&
            (item.duration <= Duration.zero ||
                saved < item.duration - const Duration(seconds: 5))) {
          resumePosition = saved;
          _position = saved;
          _emit();
        }
      } catch (_) {
        // 读取进度失败时从头播放
      }
    }

    final ok = await _loadWithRetries(
      item,
      startPosition: resumePosition,
      generation: generation,
      autoPlay: autoPlay,
      maxAttempts: maxLoadAttempts,
    );
    if (generation != _loadGeneration) return;
    _loading = false;
    if (!ok) return;
    _consecutiveFailures = 0;
    _syncFromEngine();
  }

  Future<bool> _loadWithRetries(
    PlaybackItem item, {
    Duration? startPosition,
    required int generation,
    required bool autoPlay,
    required int maxAttempts,
    bool freshEachAttempt = false,
    bool reportFinalError = true,
  }) async {
    final attempts = maxAttempts < 1 ? 1 : maxAttempts;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      if (generation != _loadGeneration) return false;
      if (attempt > 1) {
        final active = await _waitBeforeRetry(attempt - 1, generation);
        if (!active) return false;
      }
      final freshFirst = freshEachAttempt || attempt > 1;
      final ok = await _tryLoadItem(
        item,
        startPosition: startPosition,
        generation: generation,
        autoPlay: autoPlay,
        forceRefreshFirst: freshFirst,
        allowRefresh: !freshFirst,
        reportError: reportFinalError && attempt == attempts,
      );
      if (generation != _loadGeneration) return false;
      if (ok) return true;
    }
    return false;
  }

  Future<bool> _waitBeforeRetry(int retryIndex, int generation) async {
    if (retryDelay > Duration.zero) {
      await Future<void>.delayed(retryDelay * retryIndex);
    }
    return !_disposed && generation == _loadGeneration;
  }

  Future<bool> _tryLoadItem(
    PlaybackItem item, {
    Duration? startPosition,
    required int generation,
    required bool autoPlay,
    bool forceRefreshFirst = false,
    bool allowRefresh = true,
    bool reportError = true,
  }) async {
    Object? lastError;

    Future<AudioStream?> resolve(bool forceRefresh) async {
      try {
        return await resolveStream(item, forceRefresh: forceRefresh);
      } catch (error) {
        lastError = error;
        return null;
      }
    }

    final firstStream = await resolve(forceRefreshFirst);
    if (generation != _loadGeneration) return false;
    if (firstStream != null) {
      _syncResolvedStream(item, firstStream);
      final ok = await _tryCandidates(
        firstStream,
        startPosition: startPosition,
        generation: generation,
        autoPlay: autoPlay,
      );
      if (ok) return true;
    }

    if (allowRefresh && !forceRefreshFirst) {
      final refreshed = await resolve(true);
      if (generation != _loadGeneration) return false;
      if (refreshed != null) {
        _syncResolvedStream(item, refreshed);
        final ok = await _tryCandidates(
          refreshed,
          startPosition: startPosition,
          generation: generation,
          autoPlay: autoPlay,
        );
        if (ok) return true;
      }
    }

    if (reportError && generation == _loadGeneration) {
      _setError(_friendlyError(lastError));
    }
    return false;
  }

  Future<bool> _tryCandidates(
    AudioStream stream, {
    Duration? startPosition,
    required int generation,
    required bool autoPlay,
  }) async {
    for (final url in stream.candidates) {
      if (generation != _loadGeneration) return false;
      try {
        final loadFuture = engine.load(url, headers: stream.headers);
        if (loadTimeout > Duration.zero) {
          await loadFuture.timeout(loadTimeout);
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
        return true;
      } on TimeoutException {
        await _stopEngineOnly();
      } catch (_) {
        // 尝试下一个候选地址
      }
    }
    return false;
  }

  void _onEngineState(AudioEngineState next) {
    if (_disposed) return;
    _engineState = next;
    if (_loading) return;

    if (next.status == AudioEngineStatus.error) {
      if (!_recovering && _status != PlayerStatus.error) {
        unawaited(_recoverFromRuntimeError());
      }
      return;
    }
    if (next.status == AudioEngineStatus.completed) {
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
      if (item != null) {
        await positionStore?.clear(item.id);
      }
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
      final ok = await _loadWithRetries(
        item,
        startPosition: resumeAt,
        generation: generation,
        autoPlay: true,
        maxAttempts: maxRecoveryAttempts,
        freshEachAttempt: true,
        reportFinalError: false,
      );
      if (generation != _loadGeneration) return;
      _loading = false;
      if (ok) {
        _consecutiveFailures = 0;
        _syncFromEngine();
        return;
      }
      await _handlePlaybackFailure();
    } catch (_) {
      if (generation == _loadGeneration) {
        _loading = false;
        await _handlePlaybackFailure();
      }
    } finally {
      _recovering = false;
    }
  }

  /// 连续失败时尝试自动跳过下一首，连续失败 3 次后停止并提示。
  Future<void> _handlePlaybackFailure() async {
    _consecutiveFailures++;
    if (_consecutiveFailures >= 3 || _items.length <= 1) {
      _setError('播放失败，请检查网络连接后重试');
      return;
    }
    final nextIndex = _nextIndex(auto: true);
    if (nextIndex < 0 || nextIndex == _currentIndex) {
      _setError('播放失败，请检查网络连接或音频源是否有效');
      return;
    }
    _currentIndex = nextIndex;
    _orderPosition = _order.indexOf(nextIndex);
    await _persistQueue();
    _emit();
    await _loadCurrent();
  }

  void _setError(String message) {
    _loading = false;
    _status = PlayerStatus.error;
    _errorMessage = message;
    _emit();
  }

  String _friendlyError(Object? error) {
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
    if (_repeatMode == PlaybackRepeatMode.all) return _order.first;
    return -1;
  }

  int _previousIndex() {
    if (_items.isEmpty || _order.isEmpty) return -1;
    if (_orderPosition > 0) return _order[_orderPosition - 1];
    if (_repeatMode == PlaybackRepeatMode.all) return _order.last;
    return -1;
  }

  Future<void> _stopEngineOnly() async {
    try {
      await engine.stop();
    } catch (_) {
      // 忽略停止失败
    }
  }

  Future<void> _saveCurrentPosition() async {
    final item = currentItem;
    final store = positionStore;
    if (item == null || store == null) return;
    if (_position <= const Duration(seconds: 5)) return;
    if (_duration > Duration.zero &&
        _position >= _duration - const Duration(seconds: 3)) {
      return;
    }
    try {
      await store.save(item.id, _position);
    } catch (_) {
      // 忽略进度保存失败
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    await _saveCurrentPosition();
    await _persistQueue();
    _disposed = true;
    _loadGeneration++;
    await _engineSub.cancel();
    await engine.dispose();
    await _stateController.close();
  }
}
