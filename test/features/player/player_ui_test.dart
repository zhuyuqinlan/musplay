import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/app/app.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/audio_engine.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/domain/player_state.dart';
import 'package:musplay/features/player/presentation/now_playing_page.dart';
import 'package:musplay/features/player/presentation/queue_panel.dart';
import 'package:musplay/features/player/presentation/widgets/player_bar.dart';
import 'package:musplay/features/player/presentation/widgets/player_controls.dart';
import 'package:musplay/features/player/presentation/widgets/player_progress.dart';
import 'package:musplay/features/player/presentation/widgets/video_comments_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_audio_engine.dart';
import '../../helpers/test_playback.dart';

class _TestDioAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    final Object body = path == '/x/v2/reply/main'
        ? {
            'code': 0,
            'data': {
              'cursor': {'is_end': true, 'next': 0, 'all_count': 0},
              'replies': <Object>[],
            },
          }
        : {'code': -404, 'message': 'not found'};
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _CommentsDioAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object body = options.uri.path == '/x/v2/reply/main'
        ? {
            'code': 0,
            'data': {
              'cursor': {'is_end': true, 'next': 0, 'all_count': 10},
              'replies': [
                for (var i = 1; i <= 10; i++)
                  {
                    'rpid': 1000 + i,
                    'ctime': 1700000000,
                    'like': i,
                    'rcount': 0,
                    'member': {'mid': i, 'uname': '用户$i', 'avatar': ''},
                    'content': {'message': '评论 $i'},
                  },
              ],
            },
          }
        : {'code': -404, 'message': 'not found'};
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

PlaybackItem _item(String id, String title) => PlaybackItem(
  id: id,
  title: title,
  author: '某UP主',
  coverUrl: '',
  bvid: 'BV1xx411c7mD',
  aid: 1,
  cid: 2,
  duration: const Duration(seconds: 200),
);

PlaybackItem _multiPageItem(String id, String title, int page) => PlaybackItem(
  id: id,
  title: title,
  author: '某UP主',
  coverUrl: '',
  bvid: 'BV1xx411c7mE',
  aid: 2,
  cid: 100 + page,
  duration: const Duration(seconds: 100),
  pageNo: page,
  pageTitle: page == 1 ? '第一P' : '第二P',
  pageCount: 2,
);

Future<ProviderContainer> _pumpShell(
  WidgetTester tester,
  Size size, {
  List<PlaybackItem> queue = const [],
  FakeAudioEngine? engine,
  HttpClientAdapter? adapter,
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
      dioProvider.overrideWithValue(
        createBilibiliDio(adapter: adapter ?? _TestDioAdapter()),
      ),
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
  testWidgets('桌面端播放栏接入真实状态与队列，点击封面标题打开全屏播放详情页', (tester) async {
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'a');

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

    // 桌面端点击封面/标题打开与移动端一致的播放详情页，点返回回到桌面。
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar).first,
        matching: find.text('第二首'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(NowPlayingView), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsNothing);
    expect(find.byTooltip('选择音质'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PlayerBar),
        matching: find.byType(PlayerPlaybackModeSelector),
      ),
      findsOneWidget,
    );

    // 单一播放顺序按钮循环切换：顺序 → 随机 → 列表循环 → 单曲循环 → 顺序
    await tester.tap(find.byTooltip('顺序播放'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isTrue);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.off);

    await tester.tap(find.byTooltip('随机播放'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isFalse);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.all);

    await tester.tap(find.byTooltip('列表循环'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isFalse);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.one);

    await tester.tap(find.byTooltip('单曲循环'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isFalse);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.off);
    expect(find.byTooltip('顺序播放'), findsOneWidget);
  });

  testWidgets('移动端全屏播放页合并随机与循环为单一播放顺序按钮', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [_item('a', '移动端曲目')],
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    await tester.tap(find.text('移动端曲目'));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingView), findsOneWidget);
    // 主播放键保持屏幕水平居中，随机/循环合并后左右控件对称分布。
    expect(
      tester.getCenter(find.byType(PlayerPlayButton)).dx,
      closeTo(200, 0.5),
    );
    expect(find.byTooltip('播放队列'), findsOneWidget);

    expect(find.byTooltip('顺序播放'), findsOneWidget);
    expect(find.byTooltip('随机播放'), findsNothing);
    expect(find.byTooltip('循环：关'), findsNothing);

    await tester.tap(find.byTooltip('顺序播放'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isTrue);
    expect(find.byTooltip('随机播放'), findsOneWidget);

    await tester.tap(find.byTooltip('随机播放'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.shuffle, isFalse);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.all);
    expect(find.byTooltip('列表循环'), findsOneWidget);

    await tester.tap(find.byTooltip('列表循环'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.one);
    expect(find.byTooltip('单曲循环'), findsOneWidget);

    await tester.tap(find.byTooltip('单曲循环'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.off);
    expect(find.byTooltip('顺序播放'), findsOneWidget);
  });

  testWidgets('移动端全屏播放页拖动进度条可跳转', (tester) async {
    final engine = FakeAudioEngine();
    final container = await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [_item('a', '移动端曲目')],
      engine: engine,
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    await tester.tap(find.text('移动端曲目'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(
      find.descendant(
        of: find.byType(NowPlayingView),
        matching: find.byType(PlayerProgress),
      ),
    );
    await tester.dragFrom(
      Offset(rect.left + rect.width * 0.25, rect.center.dy),
      Offset(rect.width * 0.5, 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(engine.seeks, isNotEmpty);
    expect(engine.seeks.last.inMilliseconds, closeTo(150000, 1500));
    expect(coordinator.state.position.inMilliseconds, closeTo(150000, 2000));
  });

  testWidgets('移动端全屏播放页评论区嵌入页面滚动并保留回到顶部', (tester) async {
    final adapter = _CommentsDioAdapter();
    final container = await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [_item('a', '移动端曲目')],
      adapter: adapter,
    );

    await tester.tap(find.text('移动端曲目'));
    await tester.pumpAndSettle();

    final deferred = tester.widget<DeferredVideoCommentsPanel>(
      find.byType(DeferredVideoCommentsPanel),
    );
    expect(deferred.embedded, isTrue);
    final panel = find.byType(VideoCommentsPanel);
    expect(panel, findsOneWidget);
    expect(
      find.ancestor(of: panel, matching: find.byType(SingleChildScrollView)),
      findsOneWidget,
    );

    await tester.drag(
      find.descendant(
        of: find.byType(NowPlayingView),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();

    expect(find.text('评论 10'), findsOneWidget);
    expect(tester.getSize(panel).height, greaterThan(320));
    expect(find.text('回到顶部'), findsOneWidget);

    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(NowPlayingView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final before = scrollable.position.pixels;
    await tester.tap(find.text('回到顶部'));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, lessThan(before));
    expect(find.text('评论'), findsWidgets);
    expect(
      container.read(playbackCoordinatorProvider).state.currentItem?.id,
      'a',
    );
  });

  testWidgets('桌面端播放栏拖动进度条可跳转', (tester) async {
    final engine = FakeAudioEngine();
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('a', '桌面曲目')],
      engine: engine,
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    final rect = tester.getRect(
      find.descendant(
        of: find.byType(PlayerBar),
        matching: find.byType(PlayerProgress),
      ),
    );
    await tester.dragFrom(
      Offset(rect.left + rect.width * 0.25, rect.center.dy),
      Offset(rect.width * 0.5, 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(engine.seeks, isNotEmpty);
    expect(engine.seeks.last.inMilliseconds, closeTo(150000, 1500));
    expect(coordinator.state.position.inMilliseconds, closeTo(150000, 2000));
  });

  testWidgets('点击侧边栏 tab 会收起队列面板并跳转', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('a', '第一首')],
    );
    expect(
      container.read(playbackCoordinatorProvider).state.currentItem,
      isNotNull,
    );

    // 暂停后再打开队列面板，避免音柱循环动画阻塞 pumpAndSettle。
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();
    expect(find.byType(QueuePanelBody), findsOneWidget);

    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();
    expect(find.byType(QueuePanelBody), findsNothing);
    expect(find.text('搜索 Bilibili 视频'), findsOneWidget);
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

  testWidgets('播放队列多 P 视频点击标题展开分 P，点击分 P 行播放', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [
        _multiPageItem('multi:1', '多P视频', 1),
        _multiPageItem('multi:2', '多P视频', 2),
        _item('other', '其它曲目'),
      ],
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    // 先切到其它曲目，确认点击多 P 视频标题只展开、不改变当前播放。
    await coordinator.playAt(2);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(QueuePanelBody),
        matching: find.text('多P视频'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.currentItem?.id, 'other');
    expect(find.text('P1 · 第一P'), findsOneWidget);
    expect(find.text('P2 · 第二P'), findsOneWidget);

    // 展开后点击具体分 P 行播放对应分 P。
    await tester.tap(find.text('P1 · 第一P'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'multi:1');

    await tester.tap(find.text('P2 · 第二P'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'multi:2');

    // 再次点击标题收起分 P 列表。
    await tester.tap(
      find.descendant(
        of: find.byType(QueuePanelBody),
        matching: find.text('多P视频'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('P2 · 第二P'), findsNothing);
  });

  testWidgets('移动端播放页多 P 区块点击标题展开分 P，点击分 P 行播放', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [
        _multiPageItem('multi:1', '多P视频', 1),
        _multiPageItem('multi:2', '多P视频', 2),
      ],
    );
    final coordinator = container.read(playbackCoordinatorProvider);
    await coordinator.playAt(1);
    await tester.pumpAndSettle();

    // 暂停后打开全屏播放页，避免播放动画影响测试。
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多P视频'));
    await tester.pumpAndSettle();

    expect(find.text('P2 · 第二P'), findsOneWidget);
    expect(find.text('P1 · 第一P'), findsNothing);

    // 点击标题展开分 P 列表，不改变当前播放的 P2。
    await tester.tap(find.text('P2 · 第二P'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.currentItem?.id, 'multi:2');
    expect(find.text('P1 · 第一P'), findsOneWidget);
    expect(find.text('P2 · 第二P'), findsNWidgets(2));

    // 点击展开的分 P 行播放对应分 P。
    await tester.tap(find.text('P1 · 第一P').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(coordinator.state.currentItem?.id, 'multi:1');
  });

  testWidgets('桌面播放详情页采用多栏布局：主控制键不消失、分 P 可搜索、抽屉队列可开关', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(1440, 900),
      queue: [
        for (var i = 1; i <= 6; i++) _multiPageItem('multi:$i', '多P视频', i),
      ],
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    await tester.tap(
      find.descendant(of: find.byType(PlayerBar), matching: find.text('多P视频')),
      warnIfMissed: false,
    );
    // 暂停播放避免无限音柱动画导致 pumpAndSettle 超时。
    await tester.tap(find.byTooltip('暂停').last, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(NowPlayingView), findsOneWidget);
    // 左侧固定播放控制列：播放键、音量、倍速均可见（不因播放刷新消失）。
    expect(find.byType(PlayerPlayButton), findsOneWidget);
    expect(find.byType(PlayerVolumeControl), findsOneWidget);
    expect(find.byType(PlayerSpeedButton), findsOneWidget);

    // 主控制键区域在播放进度连续刷新（模拟 index=3 动画计时器曾被反复重置的场景）后依然显示。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPlayButton), findsOneWidget);

    // 中间分 P 列表：显示全部 6 个分 P，可过滤，点击切到 P3。
    expect(find.text('P1'), findsOneWidget);
    expect(find.text('P6'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '第一P');
    await tester.pumpAndSettle();
    expect(find.text('P1'), findsOneWidget);
    expect(find.text('P2'), findsNothing);
    // 点击 P3 之前先清空搜索框。
    await tester.tap(find.byTooltip('清除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('P3'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(coordinator.state.currentItem?.pageNo, 3);

    // 右侧评论栏独立存在（非嵌入模式卡片）。
    expect(
      tester
          .widget<VideoCommentsPanel>(find.byType(VideoCommentsPanel))
          .embedded,
      isFalse,
    );

    // 顶部「队列」按钮打开右侧抽屉，而非底部 Sheet。
    await tester.tap(find.textContaining('队列 ('));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(Drawer), findsOneWidget);
    expect(find.byType(QueuePanelBody), findsOneWidget);

    // 点击遮罩关闭抽屉，再用返回按钮关闭详情页。
    await tester.tapAt(const Offset(100, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('返回'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(NowPlayingView), findsNothing);
  });

  testWidgets('中等宽度桌面窗口（960px）播放详情页双栏布局不溢出且主控制键可见', (tester) async {
    await _pumpShell(
      tester,
      const Size(960, 680),
      queue: [
        _multiPageItem('multi:1', '多P视频', 1),
        _multiPageItem('multi:2', '多P视频', 2),
      ],
    );
    await tester.tap(
      find.descendant(
        of: find.byType(PlayerBar),
        matching: find.byTooltip('暂停'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PlayerBar), matching: find.text('多P视频')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NowPlayingView), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(PlayerPlayButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('移动端全屏播放页控制键在延迟动画期间连续刷新也不会消失', (tester) async {
    await _pumpShell(
      tester,
      const Size(400, 800),
      queue: [_item('a', '移动端曲目')],
    );
    await tester.tap(find.text('移动端曲目'));
    await tester.pump();

    // 在 120ms 延迟窗口内连续触发帧（模拟进度刷新重建 widget）。
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();

    final opacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byType(PlayerPlayButton),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(opacity.opacity, 1.0);
  });

  testWidgets('播放队列只有一首时也可以清空', (tester) async {
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('a', '唯一曲目')],
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();

    expect(find.text('播放队列 · 1 首'), findsOneWidget);
    final clearButton = find.widgetWithText(TextButton, '清空');
    expect(tester.widget<TextButton>(clearButton).onPressed, isNotNull);

    await tester.tap(clearButton);
    await tester.pumpAndSettle();
    expect(coordinator.state.queue, isEmpty);
    expect(find.byType(QueuePanelBody), findsNothing);
  });

  testWidgets('桌面播放错误时在播放栏显示文案并可重试', (tester) async {
    final engine = FakeAudioEngine(
      failingUrls: const {'https://cdn.example/test.m4s'},
    );
    final container = await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: [_item('bad', '坏曲目')],
      engine: engine,
    );

    // 错误态：标题仍显示，播放栏提供重试按钮；不弹出 SnackBar
    expect(container.read(playbackCoordinatorProvider).state.hasError, isTrue);
    expect(find.text('坏曲目'), findsWidgets);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(NowPlayingView), findsNothing);
    expect(find.byTooltip('重试'), findsOneWidget);

    // 重试调用 coordinator.retry()（会再次尝试加载）
    final before = engine.loadedUrls.length;
    await tester.tap(find.byTooltip('重试'));
    await tester.pumpAndSettle();
    expect(engine.loadedUrls.length, greaterThan(before));
    // 重试后仍失败：保持错误态，可继续重试
    expect(find.byTooltip('重试'), findsOneWidget);
  });

  testWidgets('播放进度更新不会把队列列表拉回当前曲目', (tester) async {
    final engine = FakeAudioEngine();
    final queue = [for (var i = 0; i < 30; i++) _item('$i', '队列曲目 $i')];
    await _pumpShell(
      tester,
      const Size(1280, 800),
      queue: queue,
      engine: engine,
    );

    // 暂停后打开队列，避免音柱循环动画阻塞 pumpAndSettle。
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('播放队列'));
    await tester.pumpAndSettle();

    final listFinder = find.descendant(
      of: find.byType(QueuePanelBody),
      matching: find.byType(ListView),
    );
    await tester.drag(listFinder, const Offset(0, -150));
    await tester.pumpAndSettle();

    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(QueuePanelBody),
        matching: find.byType(Scrollable),
      ),
    );
    final offsetBefore = scrollable.position.pixels;
    expect(offsetBefore, greaterThan(0));

    // 播放进度更新（当前曲目未变化）不应触发自动滚动。
    engine.emit(
      const AudioEngineState(
        status: AudioEngineStatus.ready,
        playing: false,
        position: Duration(seconds: 12),
        duration: Duration(seconds: 200),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(scrollable.position.pixels, closeTo(offsetBefore, 0.5));
  });

  test('formatClock 格式化为 m:ss / h:mm:ss，不出现插值错误文本', () {
    expect(formatClock(const Duration(seconds: 0)), '0:00');
    expect(formatClock(const Duration(seconds: 65)), '1:05');
    expect(formatClock(const Duration(seconds: 408)), '6:48');
    expect(
      formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
    expect(
      formatClock(const Duration(hours: 10, minutes: 0, seconds: 0)),
      '10:00:00',
    );
  });
}
