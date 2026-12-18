import '../models/audio_stream.dart';
import '../services/play_url_api.dart';

/// 音频流仓库：按 (bvid, cid) 缓存播放地址，支持强制刷新。
class AudioStreamRepository {
  AudioStreamRepository({required this.api});

  final PlayUrlApi api;
  final Map<String, PlayUrlResult> _cache = {};

  Future<PlayUrlResult> resolve({
    String? bvid,
    int? aid,
    required int cid,
    bool forceRefresh = false,
  }) async {
    final key = '${bvid ?? ''}:${aid ?? ''}:$cid';
    if (!forceRefresh) {
      final cached = _cache[key];
      if (cached != null && !cached.isExpired) return cached;
    }
    final result = await api.fetchAudioStreams(
      bvid: bvid,
      aid: aid,
      cid: cid,
    );
    _cache[key] = result;
    return result;
  }

  void clearCache() => _cache.clear();
}
