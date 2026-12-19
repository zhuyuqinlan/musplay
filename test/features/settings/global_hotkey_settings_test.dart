import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/settings/application/global_hotkeys_controller.dart';
import 'package:musplay/features/settings/presentation/global_hotkey_section.dart';
import 'package:musplay/platform/desktop/global_hotkey.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_global_hotkey_registrar.dart';
import '../../helpers/test_playback.dart';

Future<({ProviderContainer container, FakeGlobalHotkeyRegistrar registrar})>
_pumpSection(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final registrar = FakeGlobalHotkeyRegistrar();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      globalHotkeyRegistrarProvider.overrideWithValue(registrar),
      playbackCoordinatorProvider.overrideWith((ref) {
        final coordinator = createTestPlaybackCoordinator();
        ref.onDispose(coordinator.dispose);
        return coordinator;
      }),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: const GlobalHotkeySection(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, registrar: registrar);
}

Future<void> _pressChord(
  WidgetTester tester,
  List<LogicalKeyboardKey> keys,
) async {
  for (final key in keys) {
    await tester.sendKeyDownEvent(key);
  }
  for (final key in keys.reversed) {
    await tester.sendKeyUpEvent(key);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('全局快捷键卡片初始三项均未设置并展示桌面说明', (tester) async {
    await _pumpSection(tester);

    expect(find.text('全局快捷键'), findsOneWidget);
    for (final action in GlobalHotkeyAction.values) {
      expect(find.text(action.label), findsOneWidget);
    }
    expect(find.text('未设置'), findsNWidgets(3));
    expect(find.widgetWithText(TextButton, '设置'), findsNWidgets(3));
    expect(find.textContaining('GlobalShortcuts Portal'), findsOneWidget);
  });

  testWidgets('录制组合键后立即生效并写入配置，清除后恢复未设置', (tester) async {
    final ctx = await _pumpSection(tester);

    await tester.tap(find.widgetWithText(TextButton, '设置').first);
    await tester.pumpAndSettle();
    expect(find.text('设置全局快捷键 · 播放 / 暂停'), findsOneWidget);
    expect(find.text('请按下组合键…'), findsOneWidget);

    await _pressChord(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyP,
    ]);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Ctrl + Alt + P'), findsOneWidget);
    expect(find.text('已生效'), findsOneWidget);
    final state = ctx.container.read(globalHotkeysControllerProvider);
    expect(
      state.chords[GlobalHotkeyAction.togglePlayPause]?.label,
      'Ctrl + Alt + P',
    );
    expect(
      ctx.registrar.active[GlobalHotkeyAction.togglePlayPause]?.chord.label,
      'Ctrl + Alt + P',
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings.global_hotkeys'), contains('toggle_play_pause'));

    await tester.tap(find.byTooltip('清除快捷键'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl + Alt + P'), findsNothing);
    expect(find.text('未设置'), findsNWidgets(3));
    expect(ctx.registrar.active, isEmpty);
    expect(prefs.getString('settings.global_hotkeys'), isNull);
  });

  testWidgets('无修饰键的普通按键被拒绝，Esc 可取消录制', (tester) async {
    final ctx = await _pumpSection(tester);

    await tester.tap(find.widgetWithText(TextButton, '设置').first);
    await tester.pumpAndSettle();
    await _pressChord(tester, [LogicalKeyboardKey.keyA]);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('请按住 Ctrl / Alt / Shift / Super 之一'), findsOneWidget);
    expect(ctx.registrar.active, isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('未设置'), findsNWidgets(3));
  });

  testWidgets('注册失败时停留在录制弹窗并显示原因', (tester) async {
    final ctx = await _pumpSection(tester);

    ctx.registrar.nextError = PlatformException(
      code: 'register_failed',
      message: 'Platform registration failed',
    );
    await tester.tap(find.widgetWithText(TextButton, '设置').first);
    await tester.pumpAndSettle();
    await _pressChord(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyP,
    ]);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('可能已被系统或其他应用占用'),
      ),
      findsOneWidget,
    );
    expect(find.text('未设置'), findsNWidgets(3));

    // 再次录制同一组合键（失败原因已消费）可成功保存并关闭弹窗
    await _pressChord(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyP,
    ]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Ctrl + Alt + P'), findsOneWidget);
  });

  testWidgets('重复组合键会提示并保持原配置', (tester) async {
    final ctx = await _pumpSection(tester);

    await tester.tap(find.widgetWithText(TextButton, '设置').first);
    await tester.pumpAndSettle();
    await _pressChord(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyP,
    ]);
    expect(find.text('Ctrl + Alt + P'), findsOneWidget);

    // 第二项（上一首）使用相同组合键
    await tester.tap(find.widgetWithText(TextButton, '设置').first);
    await tester.pumpAndSettle();
    expect(find.text('设置全局快捷键 · 上一首'), findsOneWidget);
    await _pressChord(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyP,
    ]);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('已用于「播放 / 暂停」'), findsOneWidget);
    final state = ctx.container.read(globalHotkeysControllerProvider);
    expect(state.chords.containsKey(GlobalHotkeyAction.previous), isFalse);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
  });
}
