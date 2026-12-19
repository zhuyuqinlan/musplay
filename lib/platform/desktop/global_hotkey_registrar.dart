import 'dart:async';
import 'dart:io' show Platform;

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:uni_platform/uni_platform.dart';

import '../../core/constants/app_constants.dart';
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

class _RegisteredShortcut {
  const _RegisteredShortcut({
    required this.id,
    required this.chord,
    required this.shortcut,
    required this.callback,
  });

  final nativeapi.ShortcutId id;
  final GlobalHotkeyChord chord;
  final nativeapi.Shortcut shortcut;
  final GlobalHotkeyCallback callback;
}

class _PendingRegistration {
  _PendingRegistration({
    required this.action,
    required this.accelerator,
    required this.chord,
    required this.callback,
  });

  final GlobalHotkeyAction action;
  final String accelerator;
  final GlobalHotkeyChord chord;
  final GlobalHotkeyCallback callback;
  final Completer<nativeapi.Shortcut> completer =
      Completer<nativeapi.Shortcut>();
}

/// 基于 `nativeapi` 的桌面全局快捷键实现：
/// - Windows：`RegisterHotKey`
/// - Linux X11（含 XWayland 的显式 X11 应用）：`XGrabKey`
/// - Linux Wayland：`org.freedesktop.portal.GlobalShortcuts`
///
/// 与按组合键注册的做法不同，这里以动作作为稳定的注册键，并把动作名称作为
/// 描述传给桌面 Portal。KDE 等桌面会把注册键与描述持久化到系统快捷键设置；
/// 若用按键组合充当注册键，修改组合键会在系统设置中留下大量失效的
/// `Hotkey Ctrl+Alt+…` 条目。
class NativeHotkeyRegistrar implements GlobalHotkeyRegistrar {
  NativeHotkeyRegistrar({nativeapi.ShortcutManager? manager})
    : _manager = manager ?? nativeapi.ShortcutManager.instance;

  static const String registrationKeyPrefix = 'musplay.global_hotkey.';

  final nativeapi.ShortcutManager _manager;
  final Map<GlobalHotkeyAction, _RegisteredShortcut> _active = {};
  final Map<GlobalHotkeyAction, Future<void>> _queues = {};
  final Map<int, _PendingRegistration> _pending = {};
  final Map<int, nativeapi.ShortcutEvent> _earlyResults = {};
  final Map<int, GlobalHotkeyCallback> _callbacks = {};
  nativeapi.ListenerId? _listenerId;
  bool _starting = false;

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

    next.then<void>(
      (_) => clearQueue(),
      onError: (Object _, StackTrace _) {
        clearQueue();
      },
    );
    return next;
  }

  void _ensureListener() {
    _listenerId ??= _manager.addListener(_onShortcutEvent);
  }

  @override
  Future<void> register(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
    GlobalHotkeyCallback onTrigger,
  ) {
    return _enqueue(action, () async {
      final previous = _active[action];
      if (previous != null) {
        if (previous.chord == chord) {
          // 组合键未变化时只更新回调，避免无谓地重建系统注册。
          _active[action] = _RegisteredShortcut(
            id: previous.id,
            chord: chord,
            shortcut: previous.shortcut,
            callback: onTrigger,
          );
          _callbacks[previous.id] = onTrigger;
          return;
        }
        await _unregisterActive(action, previous);
      }
      try {
        await _registerNative(action, chord, onTrigger);
      } catch (_) {
        if (previous != null) {
          // 相同注册键必须先注销旧注册才能注册新组合键；新组合键失败时
          // 尽最大努力恢复旧组合键，让上层可以继续保持原绑定生效。
          try {
            await _registerNative(action, previous.chord, previous.callback);
          } catch (_) {
            // 回滚失败时保留原始错误。
          }
        }
        rethrow;
      }
    });
  }

  Future<void> _registerNative(
    GlobalHotkeyAction action,
    GlobalHotkeyChord chord,
    GlobalHotkeyCallback callback,
  ) async {
    final accelerator = globalHotkeyAccelerator(chord);
    _ensureListener();
    _starting = true;
    late final int id;
    try {
      id = _manager.requestRegistration(
        nativeapi.ShortcutOptions(
          accelerator: accelerator,
          description: globalHotkeyDescription(action),
          scope: nativeapi.ShortcutScope.global,
          enabled: true,
        ),
        globalHotkeyRegistrationKey(action),
      );
    } finally {
      _starting = false;
    }
    final early = _earlyResults.remove(id);
    _earlyResults.clear();
    if (id == 0) {
      throw _failure(accelerator);
    }
    final pending = _PendingRegistration(
      action: action,
      accelerator: accelerator,
      chord: chord,
      callback: callback,
    );
    _pending[id] = pending;
    if (early != null) {
      _completeFromEvent(id, early);
    } else {
      // Windows / X11 等立即注册的后端在 RequestRegistration 返回时就已经成功；
      // Wayland Portal 则需要等待 Registered / RegistrationFailed 事件。
      final current = _manager.getWithId(id);
      if (current != null) {
        _accept(id, pending, current);
      }
    }
    await pending.completer.future;
  }

  @override
  Future<void> unregister(GlobalHotkeyAction action) {
    return _enqueue(action, () async {
      final entry = _active[action];
      if (entry == null) return;
      await _unregisterActive(action, entry);
    });
  }

  Future<void> _unregisterActive(
    GlobalHotkeyAction action,
    _RegisteredShortcut entry,
  ) async {
    final removed = _manager.unregisterWithId(entry.id);
    if (!removed) {
      final retained = _manager.getWithId(entry.id);
      if (retained != null) {
        retained.dispose();
        throw PlatformException(
          code: 'unregister_failed',
          message: 'Unable to release system hotkey ${entry.id}.',
        );
      }
    }
    _active.remove(action);
    _callbacks.remove(entry.id);
    entry.shortcut.dispose();
  }

  @override
  Future<void> unregisterAll() async {
    for (final action in GlobalHotkeyAction.values) {
      await unregister(action);
    }
  }

  void _onShortcutEvent(nativeapi.ShortcutEvent event) {
    final id = event.shortcutId;
    if (event is nativeapi.ShortcutRegisteredEvent ||
        event is nativeapi.ShortcutRegistrationFailedEvent) {
      if (_pending.containsKey(id)) {
        _completeFromEvent(id, event);
      } else if (_starting && id != 0) {
        // 部分后端可能在 RequestRegistration 返回前就发出完成事件。
        _earlyResults[id] = event;
      }
      return;
    }
    if (event is nativeapi.ShortcutActivatedEvent) {
      _callbacks[id]?.call();
      return;
    }
    if (event is nativeapi.ShortcutUnregisteredEvent) {
      final action = _actionForId(id);
      _callbacks.remove(id);
      if (action != null) {
        final entry = _active.remove(action);
        entry?.shortcut.dispose();
      }
    }
  }

  void _completeFromEvent(int id, nativeapi.ShortcutEvent event) {
    final pending = _pending[id];
    if (pending == null) return;
    if (event is nativeapi.ShortcutRegisteredEvent) {
      final shortcut = _manager.getWithId(id);
      if (shortcut != null) {
        _accept(id, pending, shortcut);
        return;
      }
    }
    _pending.remove(id);
    if (!pending.completer.isCompleted) {
      pending.completer.completeError(
        _failure(
          pending.accelerator,
          event is nativeapi.ShortcutRegistrationFailedEvent
              ? event.errorMessage
              : null,
        ),
      );
    }
  }

  void _accept(
    int id,
    _PendingRegistration pending,
    nativeapi.Shortcut shortcut,
  ) {
    _pending.remove(id);
    _active[pending.action] = _RegisteredShortcut(
      id: id,
      chord: pending.chord,
      shortcut: shortcut,
      callback: pending.callback,
    );
    _callbacks[id] = pending.callback;
    if (!pending.completer.isCompleted) {
      pending.completer.complete(shortcut);
    }
  }

  GlobalHotkeyAction? _actionForId(int id) {
    for (final entry in _active.entries) {
      if (entry.value.id == id) return entry.key;
    }
    return null;
  }

  PlatformException _failure(String accelerator, [String? reason]) =>
      PlatformException(
        code: 'register_failed',
        message:
            reason ??
            'Unable to register system hotkey $accelerator. '
                'It may be in use or unsupported on this platform.',
      );
}

/// Portal 中持久化的动作注册键，只与动作绑定，不随组合键变化。
String globalHotkeyRegistrationKey(GlobalHotkeyAction action) =>
    '${NativeHotkeyRegistrar.registrationKeyPrefix}${action.id}';

/// 传给桌面的可读动作描述，KDE 系统快捷键设置会把它作为动作名称显示。
String globalHotkeyDescription(GlobalHotkeyAction action) => action.label;

/// 把 Flutter 物理键与修饰键转换为 nativeapi 加速器字符串。
///
/// 使用 `NativeKey<平台键码>` 保留媒体键、数字键盘与国际化按键的原始键码。
String globalHotkeyAccelerator(GlobalHotkeyChord chord) {
  final modifiers = <String>[
    for (final modifier in sortedGlobalHotkeyModifiers(chord.modifiers))
      switch (modifier) {
        GlobalHotkeyModifier.control => 'Ctrl',
        GlobalHotkeyModifier.alt => 'Alt',
        GlobalHotkeyModifier.shift => 'Shift',
        GlobalHotkeyModifier.meta => 'Meta',
      },
  ];
  final physicalKey = chord.physicalKey;
  final code = physicalKey.keyCode;
  final maximum = Platform.isWindows ? 0xff : 0x7fffffff;
  if (code == null || code <= 0 || code > maximum) {
    throw PlatformException(
      code: 'invalid_keyboard_key',
      message:
          'No native system keycode is available for ${physicalKey.debugName}.',
    );
  }
  return [...modifiers, 'NativeKey$code'].join('+');
}

/// 保留 KGlobalAccel 对象路径允许的字符；与 KDE 的 sanitizeDBusPathSegment 一致。
String kdeGlobalShortcutComponentPath(String applicationId) {
  final sanitized = applicationId.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  return '/component/$sanitized';
}

/// 清理 KDE KGlobalAccel 中不再生效的旧快捷键动作。
///
/// 旧版本用组合键充当 Portal 动作 ID，并把描述写成 `Hotkey …`；这些动作在应用
/// 退出后不再激活，但仍残留在系统快捷键设置中。在已保存的快捷键重新注册完成后
/// 调用 `Component.cleanUp`，KGlobalAccel 会移除所有未激活动作，同时保留当前
/// 已注册的动作。
Future<void> cleanUpStaleKdeGlobalShortcuts() async {
  if (!Platform.isLinux) return;
  final desktop = (Platform.environment['XDG_CURRENT_DESKTOP'] ?? '')
      .toLowerCase();
  if (!desktop.contains('kde')) return;
  DBusClient? client;
  try {
    client = DBusClient.session();
    final object = DBusRemoteObject(
      client,
      name: 'org.kde.kglobalaccel',
      path: DBusObjectPath(
        kdeGlobalShortcutComponentPath(AppConstants.applicationId),
      ),
    );
    await object
        .callMethod(
          'org.kde.kglobalaccel.Component',
          'cleanUp',
          const <DBusValue>[],
          replySignature: DBusSignature('b'),
        )
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    // 非 KDE、KGlobalAccel 未运行或组件尚未创建时忽略。
  } finally {
    try {
      await client?.close();
    } catch (_) {
      // 忽略关闭连接失败。
    }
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
