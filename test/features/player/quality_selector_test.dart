import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/data_providers.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/presentation/player_binding.dart';
import 'package:musplay/features/player/presentation/widgets/player_bar.dart';

import '../../helpers/fake_audio_engine.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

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

/// 仅承载底部播放栏，用于验证音质选择器已移入播放栏。
class _PlayerBarHarness extends ConsumerWidget {
  const _PlayerBarHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final binding = watchPlayerBinding(ref);
    final state = binding.state;
    final item = state.currentItem;
    final streamsAsync = item == null || item.isLocal
        ? null
        : ref.watch(
            playbackStreamsProvider((
              bvid: item.bvid,
              aid: item.aid,
              cid: item.cid,
            )),
          );
    final streams = streamsAsync?.value ?? const <AudioStream>[];
    return Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: PlayerBar(
          title: item?.title,
          subtitle: item?.author,
          coverUrl: item?.coverUrl,
          playing: state.isPlaying,
          loading: state.isBuffering,
          position: state.position,
          duration: state.duration,
          buffered: state.buffered,
          volume: state.volume,
          muted: state.volume <= 0,
          speed: state.speed,
          shuffle: state.shuffle,
          repeat: binding.repeatMode,
          qualityLabel: item == null || item.isLocal ? null : item.qualityLabel,
          qualityStreams: streams,
          selectedStreamId: item?.preferredStreamId,
          selectedSource: item?.preferredSource,
          queueCount: state.queue.length,
          onTogglePlay: binding.onTogglePlay,
          onPrevious: binding.onPrevious,
          onNext: binding.onNext,
          onSeek: binding.hasTrack ? binding.seek : null,
          onVolumeChanged: binding.hasTrack ? binding.setVolume : null,
          onToggleMute: binding.hasTrack ? binding.toggleMute : null,
          onSpeedChanged: binding.hasTrack ? binding.setSpeed : null,
          onPlaybackModeChanged: binding.onPlaybackModeChanged,
          onStreamSelected: binding.hasTrack && !binding.hasError
              ? binding.setPreferredStream
              : null,
          onOpenQueue: binding.hasTrack ? () {} : null,
        ),
      ),
    );
  }
}

void main() {
  testWidgets('底部播放栏音质下拉框列出全部音质并切换当前曲目音质', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': -101,
          'data': {
            'isLogin': false,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/player/wbi/playurl') {
        return _json({
          'code': 0,
          'data': {
            'dash': {
              'duration': 242,
              'audio': [
                {
                  'id': 30280,
                  'baseUrl': 'https://upos.example/192.m4s',
                  'bandwidth': 190000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
                {
                  'id': 30232,
                  'baseUrl': 'https://upos.example/132.m4s',
                  'bandwidth': 130000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
              'flac': {
                'display': true,
                'audio': {
                  'id': 30251,
                  'baseUrl': 'https://upos.example/flac.m4s',
                  'bandwidth': 900000,
                  'codecs': 'fLaC',
                  'mimeType': 'audio/mp4',
                },
              },
            },
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final engine = FakeAudioEngine();
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
        playbackCoordinatorProvider.overrideWith((ref) {
          final repository = ref.watch(audioStreamRepositoryProvider);
          final coordinator = PlaybackCoordinator(
            engine: engine,
            resolveStream: (item, {forceRefresh = false}) =>
                resolvePlaybackStream(
                  repository,
                  item,
                  forceRefresh: forceRefresh,
                ),
            retryDelay: Duration.zero,
          );
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(container.dispose);

    final item = PlaybackItem(
      id: 'BV1xx411c7mD:1001',
      title: '测试音频',
      author: 'UP 主',
      coverUrl: '',
      bvid: 'BV1xx411c7mD',
      aid: 170001,
      cid: 1001,
      duration: const Duration(seconds: 242),
    );
    final coordinator = container.read(playbackCoordinatorProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: _PlayerBarHarness()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => coordinator.playQueue([item]));
    await tester.pumpAndSettle();

    // 默认使用最佳音质，播放栏下拉框显示当前音质
    expect(coordinator.state.currentItem?.preferredStreamId, 30251);
    expect(engine.loadedUrls.last, 'https://upos.example/flac.m4s');
    expect(find.text('Hi-Res 无损'), findsOneWidget);

    await tester.tap(find.text('Hi-Res 无损'));
    await tester.pumpAndSettle();
    expect(find.text('192K'), findsWidgets);
    expect(find.text('132K'), findsWidgets);

    await tester.tap(find.text('192K').last);
    await tester.pumpAndSettle();
    expect(coordinator.state.currentItem?.preferredStreamId, 30280);
    expect(coordinator.state.currentItem?.qualityLabel, '192K');
    expect(engine.loadedUrls.last, 'https://upos.example/192.m4s');
    expect(find.text('192K'), findsWidgets);
  });
}
