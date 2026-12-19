import 'dart:async';

import 'package:musplay/platform/desktop/global_hotkey.dart';
import 'package:musplay/platform/desktop/global_hotkey_registrar.dart';

/// 测试用全局快捷键注册器：记录注册调用并允许模拟失败或延迟。
class FakeGlobalHotkeyRegistrar implements GlobalHotkeyRegistrar {
  final Map<
    GlobalHotkeyAction,
    ({GlobalHotkeyChord chord, GlobalHotkeyCallback callback})
  >
  active = {};
  final List<String> calls = [];
  Object? nextError;
  Completer<void>? pending;

  @override
  Future<void> register(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
    GlobalHotkeyCallback onTrigger,
  ) async {
    calls.add('register:${action.id}:${chord.label}');
    final pending = this.pending;
    if (pending != null) await pending.future;
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    active[action] = (chord: chord, callback: onTrigger);
  }

  @override
  Future<void> unregister(GlobalHotkeyAction action) async {
    calls.add('unregister:${action.id}');
    active.remove(action);
  }

  @override
  Future<void> unregisterAll() async {
    calls.add('unregisterAll');
    active.clear();
  }
}
