import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/settings/application/global_hotkeys_controller.dart';
import 'package:musplay/platform/desktop/global_hotkey.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_global_hotkey_registrar.dart';
import '../../helpers/test_playback.dart';

GlobalHotkeyChord _chord(
  PhysicalKeyboardKey key, {
  Set<GlobalHotkeyModifier> modifiers = const {GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt},
}) => GlobalHotkeyChord(physicalKey: key, modifiers: modifiers);

Future<void> _flush() async {
  await Future<void>.delayed(const Duration(milliseconds: 10));
}

PlaybackItem _item(String id) => PlaybackItem(
  id: id,
  title: '歌曲 $id',
  author: 'UP 主',
  coverUrl: '',
  bvid: 'BV$id',
  aid: 1,
  cid: 100,
  duration: const Duration(seconds: 200),
);

Future<
  ({
    ProviderContainer container,
    FakeGlobalHotkeyRegistrar registrar,
    PlaybackCoordinator coordinator,
    GlobalHotkeysController controller,
  })
>
_createContainer({
  Map<String, Object> initialPreferences = const {},
  PlaybackCoordinator? coordinator,
  FakeGlobalHotkeyRegistrar? registrar,
}) async {
  SharedPreferences.setMockInitialValues(initialPreferences);
  final preferences = await SharedPreferences.getInstance();
  final fakeRegistrar = registrar ?? FakeGlobalHotkeyRegistrar();
  final playback = coordinator ?? createTestPlaybackCoordinator();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      globalHotkeyRegistrarProvider.overrideWithValue(fakeRegistrar),
      playbackCoordinatorProvider.overrideWith((ref) {
        ref.onDispose(playback.dispose);
        return playback;
      }),
    ],
  );
  final controller = container.read(globalHotkeysControllerProvider.notifier);
  return (
    container: container,
    registrar: fakeRegistrar,
    coordinator: playback,
    controller: controller,
  );
}

void main() {
  group('GlobalHotkeyChord', () {
    test('校验修饰键、序列化与可读名称', () {
      final chord = _chord(PhysicalKeyboardKey.keyP);
      expect(chord.isValid, isTrue);
      expect(chord.label, 'Ctrl + Alt + P');
      expect(chord.toJson()['key'], PhysicalKeyboardKey.keyP.usbHidUsage);
      expect(chord.toJson()['modifiers'], ['control', 'alt']);

      final restored = GlobalHotkeyChord.fromJson(chord.toJson());
      expect(restored, chord);
      expect(restored?.label, 'Ctrl + Alt + P');

      final plainLetter = _chord(
        PhysicalKeyboardKey.keyA,
        modifiers: const {},
      );
      expect(plainLetter.isValid, isFalse);
      final plainSpace = _chord(PhysicalKeyboardKey.space, modifiers: const {});
      expect(plainSpace.isValid, isFalse);
      final functionKey = _chord(
        PhysicalKeyboardKey.f8,
        modifiers: const {},
      );
      expect(functionKey.isValid, isTrue);
      expect(functionKey.label, 'F8');
      final mediaKey = _chord(
        PhysicalKeyboardKey.mediaPlayPause,
        modifiers: const {},
      );
      expect(mediaKey.isValid, isTrue);
      final modifierOnly = _chord(
        PhysicalKeyboardKey.controlLeft,
        modifiers: const {GlobalHotkeyModifier.control},
      );
      expect(modifierOnly.isValid, isFalse);
      expect(
        GlobalHotkeyChord.fromJson({
          'key': 0x12345678,
          'modifiers': ['control'],
        }),
        isNull,
      );
    });
  });

  group('GlobalHotkeysController', () {
    test('初始三项均未设置，启动时不注册任何快捷键', () async {
      final ctx = await _createContainer();
      addTearDown(ctx.container.dispose);

      final state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords, isEmpty);
      for (final action in GlobalHotkeyAction.values) {
        expect(state.statusOf(action), GlobalHotkeyStatus.unset);
        expect(state.messageOf(action), isNull);
      }
      await ctx.controller.initialize();
      expect(ctx.registrar.calls, isEmpty);
      expect(ctx.registrar.active, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('settings.global_hotkeys'), isNull);
    });

    test('设置后注册、触发播放控制并持久化；支持更改与清除', () async {
      final ctx = await _createContainer();
      addTearDown(ctx.container.dispose);
      await ctx.coordinator.playQueue([_item('1'), _item('2')]);
      expect(ctx.coordinator.state.isPlaying, isTrue);

      final playChord = _chord(PhysicalKeyboardKey.keyP);
      expect(
        await ctx.controller.setChord(
          GlobalHotkeyAction.togglePlayPause,
          playChord,
        ),
        isNull,
      );
      var state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords[GlobalHotkeyAction.togglePlayPause], playChord);
      expect(
        state.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.active,
      );
      expect(
        ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]?.chord,
        playChord,
      );

      // 注册回调连接到播放协调器
      ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]!.callback();
      await _flush();
      expect(ctx.coordinator.state.isPlaying, isFalse);
      ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]!.callback();
      await _flush();
      expect(ctx.coordinator.state.isPlaying, isTrue);

      final nextChord = _chord(PhysicalKeyboardKey.arrowRight);
      await ctx.controller.setChord(GlobalHotkeyAction.next, nextChord);
      final previousChord = _chord(PhysicalKeyboardKey.arrowLeft);
      await ctx.controller.setChord(GlobalHotkeyAction.previous, previousChord);
      ctx.registrar.active[GlobalHotkeyAction.next]!.callback();
      await _flush();
      expect(ctx.coordinator.state.currentItem?.id, '2');
      ctx.registrar.active[GlobalHotkeyAction.previous]!.callback();
      await _flush();
      expect(ctx.coordinator.state.currentItem?.id, '1');

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('settings.global_hotkeys');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect(
        (decoded['toggle_play_pause'] as Map)['key'],
        PhysicalKeyboardKey.keyP.usbHidUsage,
      );
      expect(decoded['next']['modifiers'], ['control', 'alt']);
      expect(decoded['previous']['key'], PhysicalKeyboardKey.arrowLeft.usbHidUsage);

      // 更改已有动作：替换注册并更新持久化
      final changedChord = _chord(
        PhysicalKeyboardKey.keyK,
        modifiers: const {GlobalHotkeyModifier.control, GlobalHotkeyModifier.shift},
      );
      expect(
        await ctx.controller.setChord(
          GlobalHotkeyAction.togglePlayPause,
          changedChord,
        ),
        isNull,
      );
      state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords[GlobalHotkeyAction.togglePlayPause], changedChord);
      expect(
        ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]?.chord,
        changedChord,
      );
      final updated = jsonDecode(
        (await SharedPreferences.getInstance()).getString(
          'settings.global_hotkeys',
        )!,
      ) as Map<String, dynamic>;
      expect(updated['toggle_play_pause']['key'], PhysicalKeyboardKey.keyK.usbHidUsage);
      expect(updated['toggle_play_pause']['modifiers'], ['control', 'shift']);

      // 清除单项
      expect(
        await ctx.controller.clearChord(GlobalHotkeyAction.togglePlayPause),
        isNull,
      );
      state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords.containsKey(GlobalHotkeyAction.togglePlayPause), isFalse);
      expect(
        state.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.unset,
      );
      expect(ctx.registrar.active.containsKey(GlobalHotkeyAction.togglePlayPause), isFalse);
      // 清除其余项后移除持久化键
      await ctx.controller.clearChord(GlobalHotkeyAction.next);
      await ctx.controller.clearChord(GlobalHotkeyAction.previous);
      expect(
        (await SharedPreferences.getInstance()).getString('settings.global_hotkeys'),
        isNull,
      );
    });

    test('重复快捷键会被拒绝且不改变现有配置', () async {
      final ctx = await _createContainer();
      addTearDown(ctx.container.dispose);
      final chord = _chord(PhysicalKeyboardKey.keyP);
      await ctx.controller.setChord(GlobalHotkeyAction.togglePlayPause, chord);
      final callsBefore = ctx.registrar.calls.length;

      final error = await ctx.controller.setChord(
        GlobalHotkeyAction.next,
        _chord(PhysicalKeyboardKey.keyP),
      );
      expect(error, contains('播放 / 暂停'));
      expect(ctx.registrar.calls.length, callsBefore);
      final state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords.containsKey(GlobalHotkeyAction.next), isFalse);
    });

    test('注册失败时保留原快捷键并返回错误提示', () async {
      final ctx = await _createContainer();
      addTearDown(ctx.container.dispose);
      final original = _chord(PhysicalKeyboardKey.keyP);
      await ctx.controller.setChord(GlobalHotkeyAction.togglePlayPause, original);
      ctx.registrar.nextError = PlatformException(
        code: 'register_failed',
        message: 'Platform registration failed',
      );

      final error = await ctx.controller.setChord(
        GlobalHotkeyAction.togglePlayPause,
        _chord(PhysicalKeyboardKey.keyK),
      );
      expect(error, contains('占用'));
      final state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords[GlobalHotkeyAction.togglePlayPause], original);
      expect(
        state.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.active,
      );
      expect(
        ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]?.chord,
        original,
      );

      // 首次注册失败则标记失败并显示原因
      ctx.registrar.nextError = PlatformException(
        code: 'register_failed',
        message: 'Desktop does not support global shortcuts',
      );
      final nextError = await ctx.controller.setChord(
        GlobalHotkeyAction.next,
        _chord(PhysicalKeyboardKey.keyN),
      );
      expect(nextError, contains('不支持'));
      final failedState = ctx.container.read(globalHotkeysControllerProvider);
      expect(
        failedState.statusOf(GlobalHotkeyAction.next),
        GlobalHotkeyStatus.failed,
      );
      expect(failedState.messageOf(GlobalHotkeyAction.next), contains('不支持'));
    });

    test('启动时加载并注册已保存的快捷键', () async {
      final saved = _chord(
        PhysicalKeyboardKey.keyP,
        modifiers: const {GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt},
      );
      final ctx = await _createContainer(
        initialPreferences: {
          'settings.global_hotkeys': jsonEncode({
            'toggle_play_pause': saved.toJson(),
            'next': {'key': 123456, 'modifiers': ['control']},
          }),
        },
      );
      addTearDown(ctx.container.dispose);

      final initial = ctx.container.read(globalHotkeysControllerProvider);
      expect(initial.chords.keys, [GlobalHotkeyAction.togglePlayPause]);
      expect(
        initial.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.inactive,
      );

      await ctx.controller.initialize();
      final state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords[GlobalHotkeyAction.togglePlayPause], saved);
      expect(
        state.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.active,
      );
      expect(
        ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]?.chord,
        saved,
      );
      expect(ctx.registrar.calls, [
        'register:toggle_play_pause:Ctrl + Alt + P',
      ]);
      // 重复调用 initialize 不重复注册
      await ctx.controller.initialize();
      expect(ctx.registrar.calls.length, 1);
    });

    test('启动注册失败时保留保存值并标记失败', () async {
      final saved = _chord(PhysicalKeyboardKey.keyP);
      final registrar = FakeGlobalHotkeyRegistrar()
        ..nextError = PlatformException(
          code: 'register_failed',
          message: 'Shortcut approval cancelled',
        );
      final ctx = await _createContainer(
        initialPreferences: {
          'settings.global_hotkeys': jsonEncode({
            'toggle_play_pause': saved.toJson(),
          }),
        },
        registrar: registrar,
      );
      addTearDown(ctx.container.dispose);

      await ctx.controller.initialize();
      final state = ctx.container.read(globalHotkeysControllerProvider);
      expect(state.chords[GlobalHotkeyAction.togglePlayPause], saved);
      expect(
        state.statusOf(GlobalHotkeyAction.togglePlayPause),
        GlobalHotkeyStatus.failed,
      );
      expect(state.messageOf(GlobalHotkeyAction.togglePlayPause), contains('取消'));
    });
  });
}
