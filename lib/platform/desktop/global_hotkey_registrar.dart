import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import 'global_hotkey.dart';

typedef GlobalHotkeyCallback = void Function();

/// 桌面全局快捷键注册器抽象，便于在测试中替换为假实现。
abstract class GlobalHotkeyRegistrar {
  Future<void> register(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
    GlobalHotkeyCallback onTrigger,
  );

  Future<void> unregister(GlobalHotkeyAction action);

  Future<void> unregisterAll();
}

class _RegisteredHotkey {
  const _RegisteredHotkey(this.chord, this.hotKey);

  final GlobalHotkeyChord chord;
  final HotKey hotKey;
}

/// 基于 `hotkey_manager` / `nativeapi` 的实现：
/// - Windows：`RegisterHotKey`
/// - Linux X11（含 XWayland 的显式 X11 应用）：`XGrabKey`
/// - Linux Wayland：`org.freedesktop.portal.GlobalShortcuts`
class HotkeyManagerRegistrar implements GlobalHotkeyRegistrar {
  final Map<GlobalHotkeyAction, _RegisteredHotkey> _active = {};
  final Map<GlobalHotkeyAction, Future<void>> _queues = {};

  /// 同一动作的注册 / 注销串行执行，避免 Wayland Portal 等待确认期间的操作交错。
  Future<void> _enqueue(
    GlobalHotkeyAction action,
    Future<void> Function() operation,
  ) {
    final previous = _queues[action] ?? Future<void>.value();
    final next = previous.then<void>(
      (_) => operation(),
      onError: (Object _, StackTrace _) => operation(),
    );
    _queues[action] = next;
    void clearQueue() {
      if (identical(_queues[action], next)) _queues.remove(action);
    }

    next.then<void>((_) => clearQueue(), onError: (Object _, StackTrace _) {
      clearQueue();
    });
    return next;
  }

  @override
  Future<void> register(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
    GlobalHotkeyCallback onTrigger,
  ) {
    return _enqueue(action, () async {
      final hotKey = HotKey(
        identifier: 'musplay.global_hotkey.${action.id}',
        key: chord.physicalKey,
        modifiers: [
          for (final modifier in sortedGlobalHotkeyModifiers(chord.modifiers))
            _toHotKeyModifier(modifier),
        ],
        scope: HotKeyScope.system,
      );
      await hotKeyManager.register(
        hotKey,
        keyDownHandler: (_) => onTrigger(),
      );
      // 相同 identifier 的新注册成功后，hotkey_manager 会自动释放旧组合键；
      // 注册失败时保留原有 _active 记录（旧快捷键仍然有效）。
      _active[action] = _RegisteredHotkey(chord, hotKey);
    });
  }

  @override
  Future<void> unregister(GlobalHotkeyAction action) {
    return _enqueue(action, () async {
      final entry = _active[action];
      if (entry == null) return;
      await hotKeyManager.unregister(entry.hotKey);
      _active.remove(action);
    });
  }

  @override
  Future<void> unregisterAll() async {
    for (final action in GlobalHotkeyAction.values) {
      await unregister(action);
    }
  }

  HotKeyModifier _toHotKeyModifier(GlobalHotkeyModifier modifier) {
    return switch (modifier) {
      GlobalHotkeyModifier.control => HotKeyModifier.control,
      GlobalHotkeyModifier.alt => HotKeyModifier.alt,
      GlobalHotkeyModifier.shift => HotKeyModifier.shift,
      GlobalHotkeyModifier.meta => HotKeyModifier.meta,
    };
  }
}

/// 将注册失败转换为面向用户的中文提示。
String describeGlobalHotkeyError(Object error) {
  if (error is! PlatformException) {
    return '无法注册全局快捷键，请稍后重试。';
  }
  final raw = (error.message ?? '').toLowerCase();
  final code = error.code.toLowerCase();
  if (code == 'registration_cancelled' ||
      raw.contains('cancel') ||
      raw.contains('not approved') ||
      raw.contains('declined')) {
    return '已取消快捷键设置，原快捷键保持不变。';
  }
  if (code == 'invalid_keyboard_key' ||
      raw.contains('invalid accelerator') ||
      raw.contains('no native system keycode') ||
      raw.contains('no desktop shortcut name')) {
    return '桌面环境不支持该按键，请更换其他组合键。';
  }
  if (code == 'unsupported_hotkey' ||
      raw.contains('not support') ||
      raw.contains('unsupported') ||
      raw.contains('no desktop shortcut')) {
    return '当前桌面环境不支持全局快捷键（Wayland 需要支持 GlobalShortcuts 的桌面门户），可改用 X11 会话或桌面自带的快捷键配置。';
  }
  if (raw.contains('app id') ||
      raw.contains('registry') ||
      raw.contains('desktop file')) {
    return '桌面环境无法识别 Musplay 应用身份，请使用安装包安装后再设置全局快捷键。';
  }
  if (raw.contains('in use') ||
      raw.contains('unavailable') ||
      raw.contains('already') ||
      raw.contains('platform registration failed') ||
      raw.contains('unable to register system hotkey')) {
    return '快捷键注册失败，可能已被系统或其他应用占用，请更换其他组合键。';
  }
  return '无法注册全局快捷键，请更换其他组合键或检查桌面快捷键设置。';
}
