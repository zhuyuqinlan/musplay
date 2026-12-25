import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_exception.dart';
import 'package:musplay/core/utils/network_toast.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/domain/audio_engine.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/domain/player_state.dart';

import '../../helpers/fake_audio_engine.dart';

AudioStream _stream({
  String baseUrl = 'https://cdn.example/a.m4s',
  List<String> backups = const [],
  int id = 30280,
  AudioSource source = AudioSource.dash,
}) {
  return AudioStream(
    id: id,
    qualityLabel: AudioStream.qualityLabelFor(id, source),
    codecs: 'mp4a.40.2',
    mimeType: 'audio/mp4',
    bandwidth: 190000,
    baseUrl: baseUrl,
    backupUrls: backups,
    source: source,
    headers: const {
      'Referer': 'https://www.bilibili.com/',
      'User-Agent': 'test',
    },
  );
}

PlaybackItem _item(String id) {
  return PlaybackItem(
    id: id,
    title: '歌曲 $id',
    author: 'UP 主',
    coverUrl: '',
    bvid: 'BV$id',
    aid: 1,
    cid: 100,
    duration: const Duration(seconds: 200),
  );
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

class _HangingLoadAudioEngine extends FakeAudioEngine {
  @override
  Future<void> load(String url, {Map<String, String> headers = const {}}) {
    loadedUrls.add(url);
    loadedHeaders.add(Map<String, String>.from(headers));
    return Completer<void>().future;
  }
}

void main() {
  group('PlaybackCoordinator 加载与失败恢复', () {
    test('按候选地址顺序尝试并在成功后播放', () async {
      final engine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/bad.m4s'},
      );
      final coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async => _stream(
          baseUrl: 'https://cdn.example/bad.m4s',
          backups: ['https://cdn.example/good.m4s'],
        ),
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(engine.loadedUrls, [
        'https://cdn.example/bad.m4s',
        'https://cdn.example/good.m4s',
      ]);
      expect(
        engine.loadedHeaders.first['Referer'],
        'https://www.bilibili.com/',
      );
      expect(engine.playCalls, 1);
      expect(coordinator.state.status, PlayerStatus.playing);
      expect(coordinator.state.isPlaying, isTrue);
      expect(coordinator.state.currentItem?.id, '1');
    });

    test('候选全部失败时强制刷新音频流并重试一次', () async {
      final engine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/expired.m4s'},
      );
      var refreshCalls = 0;
      final coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async {
          if (forceRefresh) {
            refreshCalls++;
            return _stream(baseUrl: 'https://cdn.example/fresh.m4s');
          }
          return _stream(baseUrl: 'https://cdn.example/expired.m4s');
        },
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(refreshCalls, 1);
      expect(engine.loadedUrls, [
        'https://cdn.example/expired.m4s',
        'https://cdn.example/fresh.m4s',
      ]);
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('刷新后仍失败时进入错误状态', () async {
      final engine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/bad.m4s'},
      );
      final coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async =>
            _stream(baseUrl: 'https://cdn.example/bad.m4s'),
        retryDelay: Duration.zero,
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(coordinator.state.status, PlayerStatus.error);
      expect(coordinator.state.errorMessage, isNotEmpty);
      expect(engine.playCalls, 0);
    });

    test('网络波动导致候选全部失败时自动重试并恢复播放', () async {
      final engine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/bad.m4s'},
      );
      var resolveCalls = 0;
      final coordinator = PlaybackCoordinator(
        engine: engine,
        retryDelay: Duration.zero,
        resolveStream: (item, {forceRefresh = false}) async {
          resolveCalls++;
          if (resolveCalls < 3) {
            return _stream(baseUrl: 'https://cdn.example/bad.m4s');
          }
          return _stream(baseUrl: 'https://cdn.example/good.m4s');
        },
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(resolveCalls, 3);
      expect(engine.loadedUrls.last, 'https://cdn.example/good.m4s');
      expect(engine.playCalls, 1);
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('加载过程中网络卡死会按超时切换候选而不是一直加载', () async {
      final engine = _HangingLoadAudioEngine();
      final coordinator = PlaybackCoordinator(
        engine: engine,
        loadTimeout: const Duration(milliseconds: 5),
        retryDelay: Duration.zero,
        maxLoadAttempts: 2,
        resolveStream: (item, {forceRefresh = false}) async => _stream(
          baseUrl: 'https://cdn.example/hang.m4s',
          backups: ['https://cdn.example/hang-backup.m4s'],
        ),
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(coordinator.state.status, PlayerStatus.error);
      expect(engine.loadedUrls, [
        'https://cdn.example/hang.m4s',
        'https://cdn.example/hang-backup.m4s',
        'https://cdn.example/hang.m4s',
        'https://cdn.example/hang-backup.m4s',
        'https://cdn.example/hang.m4s',
        'https://cdn.example/hang-backup.m4s',
      ]);
      expect(engine.stopCalls, greaterThan(0));
    });

    test('播放中网络波动会多次自动重试并保持原进度恢复', () async {
      final engine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/bad.m4s'},
      );
      var resolveCalls = 0;
      final coordinator = PlaybackCoordinator(
        engine: engine,
        retryDelay: Duration.zero,
        resolveStream: (item, {forceRefresh = false}) async {
          resolveCalls++;
          if (forceRefresh && resolveCalls >= 4) {
            return _stream(baseUrl: 'https://cdn.example/good.m4s');
          }
          if (forceRefresh) {
            return _stream(baseUrl: 'https://cdn.example/bad.m4s');
          }
          return _stream(baseUrl: 'https://cdn.example/original.m4s');
        },
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.ready,
          playing: true,
          position: Duration(seconds: 42),
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();

      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.error,
          playing: false,
          position: Duration(seconds: 42),
          errorMessage: '网络错误',
        ),
      );
      // 等待 3 次恢复尝试完成（退避为 0，仅需处理微任务）。
      for (var i = 0; i < 20; i++) {
        await _flush();
      }

      expect(resolveCalls, 4);
      expect(engine.loadedUrls.last, 'https://cdn.example/good.m4s');
      expect(engine.seeks.last, const Duration(seconds: 42));
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('播放中运行时错误会刷新地址并从原位置恢复', () async {
      final engine = FakeAudioEngine();
      final resolverCalls = <bool>[];
      final coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async {
          resolverCalls.add(forceRefresh);
          return _stream(
            baseUrl: forceRefresh
                ? 'https://cdn.example/refreshed.m4s'
                : 'https://cdn.example/original.m4s',
          );
        },
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.ready,
          playing: true,
          position: Duration(seconds: 42),
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      expect(coordinator.state.position, const Duration(seconds: 42));

      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.error,
          playing: false,
          position: Duration(seconds: 42),
          errorMessage: '403',
        ),
      );
      await _flush();
      await _flush();

      expect(resolverCalls, [false, true]);
      expect(engine.loadedUrls.last, 'https://cdn.example/refreshed.m4s');
      expect(engine.seeks.last, const Duration(seconds: 42));
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('桌面引擎初始化失败时直接给出错误提示', () async {
      final engine = FakeAudioEngine();
      final coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async => _stream(),
        engineInitError: '桌面播放引擎初始化失败',
      );
      addTearDown(coordinator.dispose);

      await coordinator.playItem(_item('1'));
      await _flush();

      expect(coordinator.state.status, PlayerStatus.error);
      expect(coordinator.state.errorMessage, '桌面播放引擎初始化失败');
      expect(engine.loadedUrls, isEmpty);
    });
  });

  group('PlaybackCoordinator 队列与模式', () {
    late FakeAudioEngine engine;
    late PlaybackCoordinator coordinator;

    setUp(() {
      engine = FakeAudioEngine();
      coordinator = PlaybackCoordinator(
        engine: engine,
        resolveStream: (item, {forceRefresh = false}) async =>
            _stream(baseUrl: 'https://cdn.example/${item.id}.m4s'),
        random: Random(7),
      );
    });

    tearDown(() async {
      await coordinator.dispose();
    });

    test('上一首、下一首与自动续播', () async {
      await coordinator.playQueue([_item('1'), _item('2'), _item('3')]);
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(coordinator.state.queue, hasLength(3));

      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 1);
      expect(coordinator.state.currentItem?.id, '2');

      await coordinator.previous();
      await _flush();
      expect(coordinator.state.currentIndex, 0);

      // 模拟播放完成，自动进入下一首
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.completed,
          playing: false,
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      await _flush();
      expect(coordinator.state.currentIndex, 1);
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('手动上一首 / 下一首在队列首尾循环', () async {
      await coordinator.playQueue([_item('1'), _item('2'), _item('3')]);
      await _flush();
      expect(coordinator.state.currentIndex, 0);

      await coordinator.previous();
      await _flush();
      expect(coordinator.state.currentIndex, 2);
      expect(coordinator.state.currentItem?.id, '3');

      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(coordinator.state.currentItem?.id, '1');
    });

    test('播放超过 3 秒点击上一首仍直接切到上一首', () async {
      await coordinator.playQueue([_item('1'), _item('2')]);
      await _flush();
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 1);

      await coordinator.seek(const Duration(seconds: 30));
      await _flush();
      expect(coordinator.state.position, const Duration(seconds: 30));

      await coordinator.previous();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(coordinator.state.currentItem?.id, '1');
    });

    test('随机模式下手动上一首 / 下一首也在随机序列首尾循环', () async {
      await coordinator.playQueue([_item('1'), _item('2'), _item('3')]);
      await _flush();
      coordinator.setShuffle(true);

      await coordinator.previous();
      await _flush();
      expect(coordinator.state.currentIndex, isNot(0));
      final lastInShuffle = coordinator.state.currentIndex;

      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(lastInShuffle, isNot(0));
    });

    test('repeat one 自动重播当前曲目，repeat off 末尾停止', () async {
      await coordinator.playQueue([_item('1'), _item('2')]);
      await _flush();

      coordinator.setRepeatMode(PlaybackRepeatMode.one);
      final playsBefore = engine.playCalls;
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.completed,
          playing: false,
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(engine.seeks.last, Duration.zero);
      expect(engine.playCalls, playsBefore + 1);

      coordinator.setRepeatMode(PlaybackRepeatMode.off);
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 1);
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.completed,
          playing: false,
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      await _flush();
      expect(coordinator.state.status, PlayerStatus.completed);
      expect(coordinator.state.currentIndex, 1);
    });

    test('repeat all 在末尾回到第一首', () async {
      await coordinator.playQueue([_item('1'), _item('2')]);
      await _flush();
      coordinator.setRepeatMode(PlaybackRepeatMode.all);
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 1);
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
    });

    test('单曲循环在完成后重新加载并可持续循环', () async {
      await coordinator.playQueue([_item('1'), _item('2')]);
      await _flush();
      coordinator.setRepeatMode(PlaybackRepeatMode.one);

      final loadsBefore = engine.loadedUrls.length;
      final playsBefore = engine.playCalls;
      for (var round = 0; round < 2; round++) {
        engine.emit(
          const AudioEngineState(
            status: AudioEngineStatus.completed,
            playing: false,
            duration: Duration(seconds: 200),
          ),
        );
        await _flush();
        await _flush();
        expect(coordinator.state.currentIndex, 0);
        expect(coordinator.state.currentItem?.id, '1');
        expect(coordinator.state.status, PlayerStatus.playing);
        expect(engine.loadedUrls.length, loadsBefore + round + 1);
        expect(engine.playCalls, playsBefore + round + 1);
      }
    });

    test('repeat all 自动播完末尾后重头播放', () async {
      await coordinator.playQueue([_item('1'), _item('2')]);
      await _flush();
      coordinator.setRepeatMode(PlaybackRepeatMode.all);
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentIndex, 1);

      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.completed,
          playing: false,
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      await _flush();
      expect(coordinator.state.currentIndex, 0);
      expect(coordinator.state.currentItem?.id, '1');
      expect(coordinator.state.status, PlayerStatus.playing);
      expect(engine.seeks.last, Duration.zero);
    });

    test('播放完成后再次播放会重新加载曲目', () async {
      await coordinator.playQueue([_item('1')]);
      await _flush();
      engine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.completed,
          playing: false,
          duration: Duration(seconds: 200),
        ),
      );
      await _flush();
      await _flush();
      expect(coordinator.state.status, PlayerStatus.completed);

      final loadsBefore = engine.loadedUrls.length;
      await coordinator.play();
      await _flush();
      expect(engine.loadedUrls.length, loadsBefore + 1);
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('playNext 将已在队列中的曲目移动到当前曲目之后', () async {
      await coordinator.playQueue([_item('1'), _item('2'), _item('3')]);
      await _flush();
      expect(coordinator.state.currentItem?.id, '1');

      expect(await coordinator.addToQueue(_item('3'), playNext: true), isTrue);
      expect(coordinator.state.queue.map((e) => e.id).toList(), [
        '1',
        '3',
        '2',
      ]);
      expect(coordinator.state.currentItem?.id, '1');
      // 当前曲目本身不可重复设为下一首
      expect(await coordinator.addToQueue(_item('1'), playNext: true), isFalse);
    });

    test('随机播放时 playNext 插入曲目仍紧跟在当前曲目之后', () async {
      final items = [for (var i = 0; i < 5; i++) _item('$i')];
      await coordinator.playQueue(items, startIndex: 2);
      await _flush();
      coordinator.setShuffle(true);
      expect(await coordinator.addToQueue(_item('x'), playNext: true), isTrue);
      await coordinator.next();
      await _flush();
      expect(coordinator.state.currentItem?.id, 'x');
    });

    test('初始加载失败时自动跳过坏曲目', () async {
      final localEngine = FakeAudioEngine(
        failingUrls: {'https://cdn.example/1.m4s'},
      );
      final local = PlaybackCoordinator(
        engine: localEngine,
        retryDelay: Duration.zero,
        resolveStream: (item, {forceRefresh = false}) async =>
            _stream(baseUrl: 'https://cdn.example/${item.id}.m4s'),
      );
      addTearDown(local.dispose);

      await local.playQueue([_item('1'), _item('2')]);
      await _flush();

      expect(local.state.currentItem?.id, '2');
      expect(local.state.status, PlayerStatus.playing);
      expect(local.state.errorMessage, isNull);
    });

    test('随机播放保持当前曲目且遍历整个队列', () async {
      final items = [for (var i = 0; i < 6; i++) _item('$i')];
      await coordinator.playQueue(items, startIndex: 2);
      await _flush();
      coordinator.setShuffle(true);
      expect(coordinator.state.shuffle, isTrue);
      expect(coordinator.state.currentIndex, 2);

      final visited = <int>{coordinator.state.currentIndex};
      for (var i = 0; i < 5; i++) {
        await coordinator.next();
        await _flush();
        visited.add(coordinator.state.currentIndex);
      }
      expect(visited, hasLength(6));

      coordinator.setShuffle(false);
      expect(coordinator.state.shuffle, isFalse);
      expect(coordinator.state.currentIndex, isNotNull);
    });

    test('加入队列去重、playNext 插入与移除当前项', () async {
      await coordinator.playQueue([_item('1'), _item('3')]);
      await _flush();

      expect(await coordinator.addToQueue(_item('2')), isTrue);
      expect(await coordinator.addToQueue(_item('2')), isFalse);
      expect(coordinator.state.queue.map((e) => e.id).toList(), [
        '1',
        '3',
        '2',
      ]);

      expect(await coordinator.addToQueue(_item('4'), playNext: true), isTrue);
      expect(coordinator.state.queue.map((e) => e.id).toList(), [
        '1',
        '4',
        '3',
        '2',
      ]);

      await coordinator.removeAt(0);
      await _flush();
      expect(coordinator.state.queue.map((e) => e.id).toList(), [
        '4',
        '3',
        '2',
      ]);
      expect(coordinator.state.currentItem?.id, '4');

      await coordinator.clearQueue();
      expect(coordinator.state.queue, isEmpty);
      expect(coordinator.state.currentItem, isNull);
      expect(coordinator.state.status, PlayerStatus.idle);
    });

    test('音频流解析挂起超过 resolveStreamTimeout 会超时停止加载并报错', () async {
      final reported = <BilibiliOfflineException>[];
      final orig = reportNetworkOffline;
      reportNetworkOffline = reported.add;
      addTearDown(() => reportNetworkOffline = orig);

      final offlineEngine = FakeAudioEngine();
      final c = PlaybackCoordinator(
        engine: offlineEngine,
        resolveStreamTimeout: const Duration(milliseconds: 50),
        resolveStream: (item, {forceRefresh = false}) =>
            Completer<AudioStream?>().future,
      );
      addTearDown(c.dispose);

      await c.playItem(_item('hang-resolve'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await _flush();

      expect(c.state.status, PlayerStatus.error);
      expect(c.state.isBuffering, isFalse);
      expect(c.state.errorMessage, contains('超时'));
      expect(reported, isNotEmpty);
    });

    test('播放中持续缓冲超过 bufferingTimeout 看门狗后停止转圈并报错', () async {
      final bufferEngine = FakeAudioEngine();
      final c = PlaybackCoordinator(
        engine: bufferEngine,
        bufferingTimeout: const Duration(milliseconds: 50),
        resolveStream: (item, {forceRefresh = false}) async => _stream(
          baseUrl: 'https://cdn.example/unreachable.m4s',
          backups: const [],
        ),
      );
      addTearDown(c.dispose);

      await c.playItem(_item('buffering'));
      // 模拟断网后底层播放器进入 buffering 且一直不恢复（每次轮询都发 buffering）。
      bufferEngine.emit(
        const AudioEngineState(
          status: AudioEngineStatus.buffering,
          playing: true,
          duration: Duration(seconds: 100),
        ),
      );
      await _flush();
      expect(c.state.isBuffering, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 200));
      await _flush();
      expect(c.state.status, PlayerStatus.error);
      expect(c.state.isBuffering, isFalse);
    });

    test('延迟提交：播放本地 A 时点未缓存 B 失败不打断 A 且不切换状态', () async {
      final engine = FakeAudioEngine();
      final messages = <String>[];
      final origMsg = reportActionMessage;
      final origOffline = reportNetworkOffline;
      reportActionMessage = messages.add;
      reportNetworkOffline = (e) => messages.add(e.message);
      addTearDown(() {
        reportActionMessage = origMsg;
        reportNetworkOffline = origOffline;
      });

      final c = PlaybackCoordinator(
        engine: engine,
        retryDelay: Duration.zero,
        resolveStream: (item, {forceRefresh = false}) async {
          if (item.id == 'b') {
            throw const BilibiliOfflineException(
              BilibiliOfflineException.offlineMessage,
            );
          }
          return _stream(baseUrl: 'https://cdn.example/${item.id}.m4s');
        },
      );
      addTearDown(c.dispose);

      await c.playQueue([_item('a'), _item('c')], startIndex: 0);
      await _flush();
      await c.seek(const Duration(seconds: 30));
      expect(c.state.currentItem?.id, 'a');
      expect(c.state.status, PlayerStatus.playing);

      await c.playItem(_item('b'));
      await _flush();

      expect(c.state.hasError, isFalse);
      expect(c.state.currentItem?.id, 'a');
      expect(c.state.queue.map((e) => e.id).toList(), ['a', 'c']);
      expect(c.state.status, PlayerStatus.playing);
      expect(engine.loadedUrls, isNot(contains('https://cdn.example/b.m4s')));
      expect(messages, isNotEmpty);
    });

    test('延迟提交：B 解析成功后才切换 currentItem 为 B 并从头播放', () async {
      final engine = FakeAudioEngine();
      final resolveCompleter = Completer<void>();
      final c = PlaybackCoordinator(
        engine: engine,
        retryDelay: Duration.zero,
        resolveStream: (item, {forceRefresh = false}) async {
          if (item.id == 'b') await resolveCompleter.future;
          return _stream(baseUrl: 'https://cdn.example/${item.id}.m4s');
        },
      );
      addTearDown(c.dispose);

      await c.playItem(_item('a'));
      await _flush();
      expect(c.state.currentItem?.id, 'a');

      final switching = c.playItem(_item('b'));
      await _flush();
      expect(c.state.currentItem?.id, 'a');

      resolveCompleter.complete();
      await switching;
      await _flush();
      expect(c.state.currentItem?.id, 'b');
      expect(c.state.queue.map((e) => e.id).toList(), ['b']);
      expect(c.state.status, PlayerStatus.playing);
    });

    test('播放列表为空时加入队列会直接开始播放', () async {
      expect(await coordinator.addToQueue(_item('1')), isTrue);
      await _flush();
      expect(coordinator.state.currentItem?.id, '1');
      expect(coordinator.state.status, PlayerStatus.playing);
    });

    test('音量、倍速与 seek 同步到引擎并反映到状态', () async {
      await coordinator.playItem(_item('1'));
      await _flush();

      await coordinator.setVolume(0.4);
      await coordinator.setSpeed(1.5);
      await coordinator.seek(const Duration(seconds: 30));
      await _flush();

      expect(engine.volumes.last, 0.4);
      expect(engine.speeds.last, 1.5);
      expect(coordinator.state.volume, 0.4);
      expect(coordinator.state.speed, 1.5);
      expect(coordinator.state.position, const Duration(seconds: 30));

      await coordinator.setVolume(2.0);
      await coordinator.setSpeed(10.0);
      expect(engine.volumes.last, 1.0);
      expect(engine.speeds.last, 3.0);
    });

    test('每次播放都从头开始，不恢复上次进度', () async {
      final localEngine = FakeAudioEngine();
      final local = PlaybackCoordinator(
        engine: localEngine,
        resolveStream: (item, {forceRefresh = false}) async => _stream(),
      );
      addTearDown(local.dispose);

      await local.playItem(_item('1'));
      await _flush();
      await local.seek(const Duration(seconds: 55));
      await local.pause();
      await _flush();
      final seeksBeforeReload = localEngine.seeks.length;

      await local.playItem(_item('2'));
      await _flush();
      await local.playItem(_item('1'));
      await _flush();

      // 不记录进度：重新加载后不再 seek 到上次位置，从头播放。
      expect(
        localEngine.seeks.sublist(seeksBeforeReload),
        everyElement(Duration.zero),
      );
      expect(local.state.position, Duration.zero);
    });
  });
}
