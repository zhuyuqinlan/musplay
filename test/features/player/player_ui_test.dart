import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/app/app.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/presentation/now_playing_page.dart';
import 'package:musplay/features/player/presentation/queue_panel.dart';
import 'package:musplay/features/player/presentation/widgets/player_bar.dart';
import 'package:musplay/features/player/presentation/widgets/player_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_audio_engine.dart';
import '../../helpers/test_playback.dart';

PlaybackItem _item(String id, String title) => PlaybackItem(
  id: id,
  title: title,
  author: '某UP主',
  coverUrl: '',
  bvid: 'BV1xx411c7mD',
  aid: 1,
  cid: 2,
  duration: const Duration(seconds: 200),
  preferredQualityLabel: '192K',
);

Future<ProviderContainer> _pumpShell(
  WidgetTester tester,
  Size size, {
  List<PlaybackItem> queue = const [],
  FakeAudioEngine? engine,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      playbackCoordinatorProvider.overrideWith((ref) {
        final coordinator = createTestPlaybackCoordinator(engine: engine);
        ref.onDispose(coordinator.dispose);
        return coordinator;
      }),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const MusplayApp()),
  );
  await tester.pumpAndSettle();

  final coordinator = container.read(playbackCoordinatorProvider);
  if (queue.isNotEmpty) {
    await coordinator.playQueue(queue);
    await tester.pumpAndSettle();
  }
  return container;
}

void main() {
  testWidgets('桌面端播放栏接入真实状态并可打开全屏页与队列', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('a', '第一首'), _item('b', '第二首')],
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    // 播放栏显示当前曲目，空闲文案消失
    expect(find.text('第一首'), findsWidgets);
    expect(find.text('未在播放'), findsNothing);

    // 点击播放/暂停键调用 togglePlayPause
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    expect(coordinator.state.isPlaying, isFalse);

    // 点击下一首
    await tester.tap(find.byTooltip('下一首'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'b');

    // 打开队列面板：显示当前曲目高亮与数量
    // 暂停后不再有音柱循环动画，可以安全 pumpAndSettle
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();
    expect(find.text('播放队列 · 2 首'), findsOneWidget);
    expect(find.byType(QueuePanelBody), findsOneWidget);

    // 点击队列项切换
    final tileFinder = find.descendant(
      of: find.byType(QueuePanelBody),
      matching: find.text('第一首'),
    );
    await tester.tap(tileFinder.first);
    // playAt 会恢复播放，音柱重新开始循环动画，用固定时长 pump
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'a');

    // 队列 ≤ 1 时禁用清空
    expect(find.widgetWithText(TextButton, '清空'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(QueuePanelBody),
        matching: find.text('第二首'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'b');

    // 点击队列面板外区域关闭面板
    await tester.tapAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    expect(find.byType(QueuePanelBody), findsNothing);

    // 点击播放栏封面/标题打开全屏播放页（当前为第二首）
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar).first,
        matching: find.text('第二首'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(NowPlayingView), findsOneWidget);

    // 全屏页：随机、循环
    final inFullscreen = find.descendant(
      of: find.byType(NowPlayingView),
      matching: find.byType(PlayerShuffleButton),
    );
    await tester.tap(inFullscreen);
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isTrue);
    await tester.tap(
      find.descendant(
        of: find.byType(NowPlayingView),
        matching: find.byType(PlayerRepeatButton),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.repeatMode.name, 'all');

    // 关闭全屏页
    await tester.tap(find.byTooltip('收起'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(NowPlayingView), findsNothing);
  });

  testWidgets('移动端有曲目时显示紧凑播放条并可打开全屏页', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [_item('a', '移动端曲目')],
    );

    expect(find.text('移动端曲目'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('移动端曲目'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);

    // 无曲目时不占空间
    await container.read(playbackCoordinatorProvider).clearQueue();
    await tester.pumpAndSettle();
    expect(find.text('移动端曲目'), findsNothing);
  });

  testWidgets('播放错误时显示可读文案，全屏页提供重试', (tester) async {
    final engine = FakeAudioEngine(
      failingUrls: const {'https://cdn.example/test.m4s'},
    );
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('bad', '坏曲目')],
      engine: engine,
    );

    // 错误态：标题仍显示，并在全屏页提供重试
    expect(container.read(playbackCoordinatorProvider).state.hasError, isTrue);
    expect(find.text('坏曲目'), findsWidgets);
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar).first,
        matching: find.text('坏曲目'),
      ),
    );
    await tester.pumpAndSettle();
    // 错误提示 SnackBar 不遮挡播放栏，全屏页可正常打开
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    // 重试调用 coordinator.retry()（会再次尝试加载）
    final before = engine.loadedUrls.length;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(engine.loadedUrls.length, greaterThan(before));
    // 重试后仍失败：保持错误态，可继续重试
    expect(find.text('重试'), findsOneWidget);
  });
}
