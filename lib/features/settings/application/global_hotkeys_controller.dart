import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences.dart';
import '../../../platform/desktop/global_hotkey.dart';
import '../../../platform/desktop/global_hotkey_registrar.dart';
import '../../player/application/playback_coordinator.dart';
import '../../player/application/player_providers.dart';

/// 全局快捷键的运行时状态。
enum GlobalHotkeyStatus { unset, inactive, registering, active, failed }

class GlobalHotkeysState {
  const GlobalHotkeysState({
    this.chords = const {},
    this.statuses = const {},
    this.messages = const {},
  });

  /// 已保存的快捷键绑定（初始为空，全部未设置）。
  final Map<GlobalHotkeyAction, GlobalHotkeyChord> chords;

  final Map<GlobalHotkeyAction, GlobalHotkeyStatus> statuses;

  /// 每个动作最近一次错误提示。
  final Map<GlobalHotkeyAction, String> messages;

  GlobalHotkeyStatus statusOf(GlobalHotkeyAction action) =>
      statuses[action] ??
      (chords.containsKey(action)
          ? GlobalHotkeyStatus.inactive
          : GlobalHotkeyStatus.unset);

  String? messageOf(GlobalHotkeyAction action) => messages[action];
}

/// 全局快捷键注册器；测试中覆盖为假实现。
final globalHotkeyRegistrarProvider = Provider<GlobalHotkeyRegistrar>(
  (ref) => HotkeyManagerRegistrar(),
);

/// 管理三个桌面全局快捷键的配置、持久化与注册。
final globalHotkeysControllerProvider =
    NotifierProvider<GlobalHotkeysController, GlobalHotkeysState>(
      GlobalHotkeysController.new,
    );

class GlobalHotkeysController extends Notifier<GlobalHotkeysState> {
  bool _initialized = false;
  bool _disposed = false;
  final Map<GlobalHotkeyAction, int> _generations = {};

  @override
  GlobalHotkeysState build() {
    ref.onDispose(() => _disposed = true);
    return _loadPersisted();
  }

  GlobalHotkeysState _loadPersisted() {
    final raw = ref.watch(settingsStoreProvider).readGlobalHotkeysJson();
    if (raw == null || raw.isEmpty) return const GlobalHotkeysState();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const GlobalHotkeysState();
      final chords = <GlobalHotkeyAction, GlobalHotkeyChord>{};
      for (final entry in decoded.entries) {
        final action = GlobalHotkeyAction.fromId('${entry.key}');
        if (action == null) continue;
        final chord = GlobalHotkeyChord.fromJson(entry.value);
        if (chord == null) continue;
        chords[action] = chord;
      }
      return GlobalHotkeysState(chords: chords);
    } catch (_) {
      return const GlobalHotkeysState();
    }
  }

  /// 应用启动时注册已保存的快捷键；未设置时不做任何事。
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    for (final action in GlobalHotkeyAction.values) {
      final chord = state.chords[action];
      if (chord == null) continue;
      await _registerSaved(action, chord);
    }
  }

  Future<void> _registerSaved(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
  ) async {
    final generation = _bumpGeneration(action);
    _setStatus(action, GlobalHotkeyStatus.registering);
    final coordinator = ref.read(playbackCoordinatorProvider);
    try {
      await ref
          .read(globalHotkeyRegistrarProvider)
          .register(action, chord, _callbackFor(action, coordinator));
    } catch (error) {
      if (_disposed || generation != _generations[action]) return;
      _setStatus(
        action,
        GlobalHotkeyStatus.failed,
        message: describeGlobalHotkeyError(error),
      );
      return;
    }
    if (_disposed ||
        generation != _generations[action] ||
        state.chords[action] != chord) {
      return;
    }
    final statuses = {
      ...state.statuses,
      action: GlobalHotkeyStatus.active,
    };
    final messages = {...state.messages}..remove(action);
    state = GlobalHotkeysState(
      chords: state.chords,
      statuses: statuses,
      messages: messages,
    );
  }

  /// 设置 / 修改某个动作的快捷键；返回 null 表示成功，否则返回可读错误。
  Future<String?> setChord(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
  ) async {
    if (!chord.isValid) {
      return '请按住 Ctrl / Alt / Shift / Super 之一，或使用 F1–F24 / 媒体键。';
    }
    for (final entry in state.chords.entries) {
      if (entry.key != action && entry.value == chord) {
        return '该快捷键已用于「${entry.key.label}」，请更换组合键。';
      }
    }
    final previousStatus = state.statusOf(action);
    if (previousStatus == GlobalHotkeyStatus.registering) {
      return '正在等待桌面环境确认上一个快捷键，请稍候。';
    }
    final previousChord = state.chords[action];
    if (previousChord == chord &&
        previousStatus == GlobalHotkeyStatus.active) {
      return null;
    }

    final generation = _bumpGeneration(action);
    _setStatus(action, GlobalHotkeyStatus.registering);
    final coordinator = ref.read(playbackCoordinatorProvider);
    try {
      await ref
          .read(globalHotkeyRegistrarProvider)
          .register(action, chord, _callbackFor(action, coordinator));
    } catch (error) {
      if (_disposed || generation != _generations[action]) return null;
      final message = describeGlobalHotkeyError(error);
      if (previousChord != null &&
          previousStatus == GlobalHotkeyStatus.active) {
        // 新快捷键注册失败时，原快捷键仍保持有效。
        _setStatus(action, GlobalHotkeyStatus.active);
      } else {
        _setStatus(action, GlobalHotkeyStatus.failed, message: message);
      }
      return message;
    }
    if (_disposed || generation != _generations[action]) return null;

    final chords = {...state.chords, action: chord};
    await _persist(chords);
    if (_disposed || generation != _generations[action]) return null;
    final statuses = {...state.statuses, action: GlobalHotkeyStatus.active};
    final messages = {...state.messages}..remove(action);
    state = GlobalHotkeysState(
      chords: chords,
      statuses: statuses,
      messages: messages,
    );
    return null;
  }

  /// 清除某个动作的快捷键并注销系统注册。
  Future<String?> clearChord(GlobalHotkeyAction action) async {
    _bumpGeneration(action);
    String? errorMessage;
    try {
      await ref.read(globalHotkeyRegistrarProvider).unregister(action);
    } catch (error) {
      errorMessage = describeGlobalHotkeyError(error);
    }
    if (_disposed) return errorMessage;
    final chords = {...state.chords}..remove(action);
    await _persist(chords);
    if (_disposed) return errorMessage;
    final statuses = {...state.statuses}..remove(action);
    final messages = {...state.messages}..remove(action);
    if (errorMessage != null) messages[action] = errorMessage;
    state = GlobalHotkeysState(
      chords: chords,
      statuses: statuses,
      messages: messages,
    );
    return errorMessage;
  }

  int _bumpGeneration(GlobalHotkeyAction action) {
    final next = (_generations[action] ?? 0) + 1;
    _generations[action] = next;
    return next;
  }

  void _setStatus(
    GlobalHotkeyAction action,
    GlobalHotkeyStatus status, {
    String? message,
  }) {
    if (_disposed) return;
    final statuses = {...state.statuses, action: status};
    final messages = {...state.messages};
    if (message == null) {
      messages.remove(action);
    } else {
      messages[action] = message;
    }
    state = GlobalHotkeysState(
      chords: state.chords,
      statuses: statuses,
      messages: messages,
    );
  }

  Future<void> _persist(Map<GlobalHotkeyAction, GlobalHotkeyChord> chords) async {
    final store = ref.read(settingsStoreProvider);
    try {
      if (chords.isEmpty) {
        await store.clearGlobalHotkeys();
      } else {
        final payload = {
          for (final entry in chords.entries)
            entry.key.id: entry.value.toJson(),
        };
        await store.writeGlobalHotkeysJson(jsonEncode(payload));
      }
    } catch (_) {
      // 持久化失败不影响本次会话内的快捷键注册。
    }
  }

  GlobalHotkeyCallback _callbackFor(
    GlobalHotkeyAction action,
    PlaybackCoordinator coordinator,
  ) {
    return switch (action) {
      GlobalHotkeyAction.togglePlayPause =>
        () => unawaited(coordinator.togglePlayPause()),
      GlobalHotkeyAction.previous => () => unawaited(coordinator.previous()),
      GlobalHotkeyAction.next => () => unawaited(coordinator.next()),
    };
  }
}
