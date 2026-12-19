import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/platform/desktop/global_hotkey.dart';
import 'package:musplay/platform/desktop/global_hotkey_registrar.dart';

GlobalHotkeyChord _chord(
  PhysicalKeyboardKey key, {
  Set<GlobalHotkeyModifier> modifiers = const {
    GlobalHotkeyModifier.control,
    GlobalHotkeyModifier.alt,
  },
}) => GlobalHotkeyChord(physicalKey: key, modifiers: modifiers);

void main() {
  group('NativeHotkeyRegistrar 元数据', () {
    test('注册键按动作保持稳定，描述使用动作名称', () {
      final action = GlobalHotkeyAction.previous;
      expect(
        globalHotkeyRegistrationKey(action),
        'musplay.global_hotkey.previous',
      );
      expect(globalHotkeyDescription(action), '上一首');
      expect(
        GlobalHotkeyAction.values.map(globalHotkeyRegistrationKey).toSet(),
        hasLength(GlobalHotkeyAction.values.length),
      );
      for (final item in GlobalHotkeyAction.values) {
        expect(globalHotkeyRegistrationKey(item), isNot(contains('NativeKey')));
        expect(globalHotkeyDescription(item), item.label);
      }
      expect(
        kdeGlobalShortcutComponentPath('com.zhuyuqinlan.musplay'),
        '/component/com_zhuyuqinlan_musplay',
      );
    });

    test('加速器按固定顺序组合修饰键并使用原生键码', () {
      final chord = GlobalHotkeyChord(
        physicalKey: PhysicalKeyboardKey.arrowLeft,
        modifiers: const {
          GlobalHotkeyModifier.meta,
          GlobalHotkeyModifier.shift,
          GlobalHotkeyModifier.alt,
          GlobalHotkeyModifier.control,
        },
      );
      final accelerator = globalHotkeyAccelerator(chord);
      expect(accelerator, startsWith('Ctrl+Alt+Shift+Meta+NativeKey'));
      if (Platform.isLinux) {
        // GTK/X11 的 Left 方向键键码为 65361，KDE Portal 以此作为持久化键。
        expect(accelerator, 'Ctrl+Alt+Shift+Meta+NativeKey65361');
      }
    });

    test('无修饰键的独立功能键也能生成加速器', () {
      final accelerator = globalHotkeyAccelerator(
        _chord(PhysicalKeyboardKey.f9, modifiers: const {}),
      );
      expect(accelerator, startsWith('NativeKey'));
      if (Platform.isLinux) {
        expect(accelerator, 'NativeKey65478');
      }
    });
  });

  group('describeGlobalHotkeyError', () {
    test('映射取消、占用、按键不支持与桌面不支持', () {
      expect(
        describeGlobalHotkeyError(
          PlatformException(
            code: 'register_failed',
            message: 'Shortcut approval cancelled',
          ),
        ),
        contains('取消'),
      );
      expect(
        describeGlobalHotkeyError(
          PlatformException(
            code: 'register_failed',
            message: 'Accelerator unavailable or already registered',
          ),
        ),
        contains('占用'),
      );
      expect(
        describeGlobalHotkeyError(
          PlatformException(
            code: 'invalid_keyboard_key',
            message: 'No native system keycode is available for Unknown.',
          ),
        ),
        contains('不支持该按键'),
      );
      expect(
        describeGlobalHotkeyError(
          PlatformException(
            code: 'register_failed',
            message: 'Desktop does not support global shortcuts',
          ),
        ),
        contains('不支持全局快捷键'),
      );
    });
  });
}
