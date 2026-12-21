import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/bilibili_constants.dart';
import '../../../core/network/network_providers.dart';
import 'player_providers.dart';
import '../domain/player_state.dart';

/// 视频播放心跳上报（`/x/click-interface/web/heartbeat`）。
///
/// 模拟网页端播放行为：开始播放、每 60 秒、暂停 / 结束时上报一次进度。
/// 长时间静默拉流却不产生任何用户行为信号，是移动端播放被 -352 / -412
/// 风控拦截的常见诱因。上报失败静默忽略，不影响播放。
class PlaybackHeartbeatReporter {
  PlaybackHeartbeatReporter(this._ref);

  final Ref _ref;
  Timer? _timer;
  int? _startTs;
  int _realtime = 0;
  String? _currentItemId;

  /// 收到播放器状态时调用（由播放状态流驱动）。
  void onPlayerState(PlayerState state) {
    final item = state.currentItem;
    if (item == null || item.isLocal) {
      _stop();
      return;
    }
    // 切歌：上报上一首结束并重置会话。
    if (_currentItemId != null && _currentItemId != item.id) {
      _send(playType: 4, playedTime: -1);
      _reset();
    }
    _currentItemId = item.id;

    if (state.isPlaying) {
      _startTs ??= DateTime.now().millisecondsSinceEpoch ~/ 1000;
      // 开始播放信号。
      if (!_hasSentStart) {
        _hasSentStart = true;
        _send(playType: 1, playedTime: state.position.inSeconds);
      }
      _timer ??= Timer.periodic(const Duration(seconds: 60), (_) {
        _realtime += 60;
        final coordinator = _ref.read(playbackCoordinatorProvider);
        _send(playType: 0, playedTime: coordinator.state.position.inSeconds);
      });
    } else {
      if (_hasSentStart && _timer != null) {
        // 暂停信号。
        _send(playType: 2, playedTime: state.position.inSeconds);
      }
      _timer?.cancel();
      _timer = null;
    }
  }

  bool _hasSentStart = false;

  void _reset() {
    _timer?.cancel();
    _timer = null;
    _startTs = null;
    _realtime = 0;
    _hasSentStart = false;
    _currentItemId = null;
  }

  void _stop() {
    if (_hasSentStart) {
      _send(playType: 4, playedTime: -1);
    }
    _reset();
  }

  Future<void> _send({required int playType, required int playedTime}) async {
    final item = _ref.read(playbackCoordinatorProvider).state.currentItem;
    if (item == null) return;
    final mid =
        _ref
            .read(bilibiliApiClientProvider)
            .cookieStore
            .valueOf('DedeUserID') ??
        '';
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final startTs = _startTs ?? now;
    final duration = item.duration.inSeconds;
    final progress = playedTime < 0 ? duration : playedTime;
    try {
      await _ref
          .read(bilibiliApiClientProvider)
          .postFormRawJson(
            '${BilibiliConstants.apiBase}/x/click-interface/web/heartbeat',
            data: {
              'aid': item.aid > 0 ? '${item.aid}' : '',
              if (item.bvid.isNotEmpty) 'bvid': item.bvid,
              'cid': '${item.cid}',
              if (mid.isNotEmpty) 'mid': mid,
              'played_time': '$playedTime',
              'realtime': '${_realtime > 0 ? _realtime : 1}',
              'real_played_time': '${_realtime > 0 ? _realtime : 1}',
              'refer_url': BilibiliConstants.referer,
              'video_duration': '$duration',
              'last_play_progress_time': '$progress',
              'max_play_progress_time': '$progress',
              'start_ts': '$startTs',
              'type': '3',
              'dt': '2',
              'outer': '0',
              'spmid': '333.788.0.0',
              'play_type': '$playType',
            },
            includeCsrf: true,
          );
    } catch (_) {
      // 心跳上报失败静默忽略。
    }
  }

  void dispose() {
    _stop();
  }
}

/// 全局心跳上报器；监听播放器状态流。
final playbackHeartbeatProvider = Provider<PlaybackHeartbeatReporter>((ref) {
  final reporter = PlaybackHeartbeatReporter(ref);
  final subscription = ref.listen(playerStateProvider, (_, next) {
    final state = next.value;
    if (state != null) reporter.onPlayerState(state);
  });
  ref.onDispose(() {
    subscription.close();
    reporter.dispose();
  });
  return reporter;
});
