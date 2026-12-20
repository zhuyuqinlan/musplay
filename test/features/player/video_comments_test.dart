import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/presentation/widgets/video_comments_panel.dart';

ResponseBody _json(Map<String, dynamic> body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('视频评论区只读展示评论、楼中楼预览并自动加载后续评论', (tester) async {
    final adapter = _FakeAdapter((options) {
      final cursor =
          int.tryParse('${options.queryParameters['next'] ?? '0'}') ?? 0;
      if (cursor == 0) {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'is_end': false, 'next': 2, 'all_count': 21},
            'replies': [
              {
                'rpid': 1001,
                'ctime': 1700000000,
                'like': 12,
                'rcount': 2,
                'member': {'mid': 42, 'uname': '用户A', 'avatar': ''},
                'content': {
                  'message': '第一页评论 [笑哭] 😂',
                  'emote': {
                    '[笑哭]': {
                      'id': 509,
                      'text': '[笑哭]',
                      'url':
                          '//i0.hdslb.com/bfs/emote/'
                          'c3043ba94babf824dea03ce500d0e73763bf4f40.png',
                    },
                  },
                },
                'replies': [
                  {
                    'rpid': 1002,
                    'ctime': 1700000100,
                    'like': 1,
                    'member': {'mid': 43, 'uname': '用户B'},
                    'content': {
                      'message': '楼中楼预览 [doge]',
                      'emote': {
                        '[doge]': {
                          'id': 100,
                          'text': '[doge]',
                          'url': '//i0.hdslb.com/bfs/emote/doge.png',
                        },
                      },
                    },
                  },
                ],
              },
            ],
          },
        });
      }
      return _json({
        'code': 0,
        'data': {
          'cursor': {'is_end': true, 'next': 3, 'all_count': 21},
          'replies': [
            {
              'rpid': 1003,
              'ctime': 1700000200,
              'like': 3,
              'member': {'mid': 44, 'uname': '用户C'},
              'content': {'message': '第二页评论'},
            },
          ],
        },
      });
    });

    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 600,
                height: 480,
                child: VideoCommentsPanel(aid: 170001),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('评论'), findsOneWidget);
    expect(find.text('仅浏览'), findsOneWidget);
    expect(find.text('共 21 条'), findsOneWidget);
    expect(find.text('用户A'), findsOneWidget);
    expect(find.textContaining('第一页评论'), findsOneWidget);
    expect(find.textContaining('😂'), findsOneWidget);
    expect(find.textContaining('楼中楼预览'), findsOneWidget);
    expect(_bilibiliEmoteImages(tester), hasLength(2));
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(FilledButton), findsNothing);

    // 首屏内容不足以滚动时也会自动加载下一页，无需手动点击。
    expect(find.text('第二页评论'), findsOneWidget);
    expect(find.text('继续下滑自动加载更多'), findsNothing);
    expect(find.byTooltip('回到第一条评论'), findsNothing);
  });

  testWidgets('评论量很大时游标分页返回空页不会清空总数或头部', (tester) async {
    final adapter = _FakeAdapter((options) {
      final cursor =
          int.tryParse('${options.queryParameters['next'] ?? '0'}') ?? 0;
      if (cursor == 0) {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'is_end': false, 'next': 2, 'all_count': 243981},
            'replies': [
              {
                'rpid': 1,
                'ctime': 1700000000,
                'like': 1,
                'rcount': 0,
                'member': {'mid': 1, 'uname': '热门用户', 'avatar': ''},
                'content': {'message': '热门评论'},
              },
            ],
          },
        });
      }
      return _json({
        'code': 0,
        'data': {
          'cursor': {'is_end': true, 'next': 0, 'all_count': 0},
          'replies': [],
        },
      });
    });
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 600,
                height: 480,
                child: VideoCommentsPanel(aid: 170001),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('共 243981 条'), findsOneWidget);
    expect(find.text('共 0 条'), findsNothing);
    expect(find.text('热门评论'), findsOneWidget);
    expect(find.text('继续下滑自动加载更多'), findsNothing);
  });

  testWidgets('滚动到底部自动加载下一页，并可一键回到第一条评论', (tester) async {
    var nextPageRequests = 0;
    final adapter = _FakeAdapter((options) {
      final cursor =
          int.tryParse('${options.queryParameters['next'] ?? '0'}') ?? 0;
      if (cursor == 0) {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'is_end': false, 'next': 2, 'all_count': 11},
            'replies': [
              for (var i = 1; i <= 10; i++)
                {
                  'rpid': 2000 + i,
                  'ctime': 1700000000,
                  'like': i,
                  'rcount': 0,
                  'member': {'mid': i, 'uname': '用户$i', 'avatar': ''},
                  'content': {'message': '第一页评论 $i'},
                },
            ],
          },
        });
      }
      nextPageRequests++;
      return _json({
        'code': 0,
        'data': {
          'cursor': {'is_end': true, 'next': 0, 'all_count': 11},
          'replies': [
            {
              'rpid': 3001,
              'ctime': 1700000000,
              'like': 1,
              'rcount': 0,
              'member': {'mid': 99, 'uname': '末页用户', 'avatar': ''},
              'content': {'message': '第二页自动加载评论'},
            },
          ],
        },
      });
    });
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 600,
                height: 360,
                child: VideoCommentsPanel(aid: 170001),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(nextPageRequests, 0);
    expect(find.text('第一页评论 1'), findsOneWidget);
    expect(find.text('第二页自动加载评论'), findsNothing);
    expect(find.byTooltip('回到第一条评论'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();

    expect(nextPageRequests, 1);
    expect(find.text('第二页自动加载评论'), findsOneWidget);
    expect(find.text('继续下滑自动加载更多'), findsNothing);
    expect(find.text('回到第一条'), findsOneWidget);

    await tester.tap(find.text('回到第一条'));
    await tester.pumpAndSettle();

    expect(find.text('回到第一条'), findsNothing);
    expect(find.text('第一页评论 1'), findsOneWidget);
  });

  testWidgets('懒加载评论区进入视口附近后才请求评论', (tester) async {
    var commentRequests = 0;
    final adapter = _FakeAdapter((options) {
      commentRequests++;
      return _json({
        'code': 0,
        'data': {
          'cursor': {'is_end': true, 'next': 0, 'all_count': 1},
          'replies': [
            {
              'rpid': 1,
              'ctime': 1700000000,
              'like': 1,
              'rcount': 0,
              'member': {'mid': 1, 'uname': '懒加载用户', 'avatar': ''},
              'content': {'message': '懒加载评论'},
            },
          ],
        },
      });
    });
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(height: 1200),
                  SizedBox(
                    height: 420,
                    child: DeferredVideoCommentsPanel(aid: 170001),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(commentRequests, 0);
    expect(find.text('向下滚动加载评论。'), findsOneWidget);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1000),
    );
    await tester.pumpAndSettle();

    expect(commentRequests, 1);
    expect(find.text('懒加载用户'), findsOneWidget);
    expect(find.text('懒加载评论'), findsOneWidget);
  });
}

List<Image> _bilibiliEmoteImages(WidgetTester tester) {
  return tester.widgetList<Image>(find.byType(Image)).where((widget) {
    ImageProvider provider = widget.image;
    if (provider is ResizeImage) provider = provider.imageProvider;
    return provider is NetworkImage && provider.url.contains('/bfs/emote/');
  }).toList();
}
