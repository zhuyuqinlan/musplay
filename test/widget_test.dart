import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/app/app.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/application/player_providers.dart';

import 'helpers/test_playback.dart';

import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> _buildApp({Map<String, Object> initial = const {}}) async {
  SharedPreferences.setMockInitialValues(initial);
  final preferences = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      playbackCoordinatorProvider.overrideWith((ref) {
        final coordinator = createTestPlaybackCoordinator();
        ref.onDispose(coordinator.dispose);
        return coordinator;
      }),
    ],
    child: const MusplayApp(),
  );
}

void _setWindowSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('桌面端展示侧边栏、首页内容与底部播放栏', (tester) async {
    _setWindowSize(tester, const Size(1280, 800));

    await tester.pumpWidget(await _buildApp());
    await tester.pumpAndSettle();

    expect(find.text('把 Bilibili 的声音，留在 Musplay。'), findsOneWidget);
    expect(find.text('未在播放'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('搜索'), findsWidgets);
    expect(find.textContaining('阶段'), findsNothing);
    expect(find.text('开发进度'), findsNothing);
    expect(find.text('歌单'), findsNothing);
    expect(find.text('本地收藏'), findsNothing);
    expect(find.text('使用提示'), findsOneWidget);
  });

  testWidgets('移动端展示底部导航并切换到搜索页', (tester) async {
    _setWindowSize(tester, const Size(400, 800));

    await tester.pumpWidget(await _buildApp());
    await tester.pumpAndSettle();

    final navigationBar = find.byType(NavigationBar);
    expect(navigationBar, findsOneWidget);
    expect(find.textContaining('阶段'), findsNothing);
    expect(find.text('开发进度'), findsNothing);
    expect(find.text('歌单'), findsNothing);
    expect(find.text('更多入口'), findsOneWidget);
    for (final label in ['首页', '搜索', '收藏夹', '下载', '设置']) {
      expect(
        find.descendant(of: navigationBar, matching: find.text(label)),
        findsOneWidget,
      );
    }

    await tester.tap(
      find.descendant(of: navigationBar, matching: find.text('搜索')),
    );
    await tester.pumpAndSettle();

    expect(find.text('搜索 Bilibili 视频'), findsOneWidget);
  });

  testWidgets('移动端窄屏下首页、收藏夹与设置页布局正常且无本地收藏', (tester) async {
    _setWindowSize(tester, const Size(360, 640));

    await tester.pumpWidget(await _buildApp());
    await tester.pumpAndSettle();
    expect(find.text('更多入口'), findsOneWidget);
    expect(find.text('本地收藏'), findsNothing);

    final navigationBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navigationBar, matching: find.text('收藏夹')),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录后查看 Bilibili 收藏夹'), findsOneWidget);
    expect(find.text('稍后再看'), findsNothing);

    await tester.tap(
      find.descendant(of: navigationBar, matching: find.text('设置')),
    );
    await tester.pumpAndSettle();
    expect(find.text('账号'), findsOneWidget);
    expect(find.text('本地收藏'), findsNothing);
  });

  testWidgets('设置页切换深色主题并写入本地设置', (tester) async {
    _setWindowSize(tester, const Size(1280, 800));

    await tester.pumpWidget(await _buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('settings.theme_mode'), 'dark');
  });

  testWidgets('启动时恢复已保存的主题模式', (tester) async {
    _setWindowSize(tester, const Size(1280, 800));

    await tester.pumpWidget(
      await _buildApp(initial: {'settings.theme_mode': 'dark'}),
    );
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });
}
