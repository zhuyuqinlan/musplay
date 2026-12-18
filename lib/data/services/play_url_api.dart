import '../../core/constants/bilibili_constants.dart';
import '../../core/network/bilibili_api_client.dart';
import '../../core/network/bilibili_exception.dart';
import '../models/audio_stream.dart';

/// 音频流解析接口（视频伴音 DASH）。
class PlayUrlApi {
  PlayUrlApi(this._client);

  final BilibiliApiClient _client;

  /// 获取视频伴音流。
  ///
  /// `fnval=4048` 请求全部可用 DASH 流（含杜比 / 无损位），实际可用音质以接口返回为准。
  Future<PlayUrlResult> fetchAudioStreams({
    String? bvid,
    int? aid,
    required int cid,
  }) async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/player/wbi/playurl',
      query: {
        'bvid': ?bvid,
        'aid': ?aid,
        'cid': cid,
        'fnval': 4048,
        'fnver': 0,
        'fourk': 1,
        'platform': 'pc',
        'otype': 'json',
      },
      wbi: true,
    );
    if (data is! Map) {
      throw const BilibiliParseException('音频流接口返回格式异常');
    }
    return PlayUrlResult.fromPlayUrlData(Map<String, dynamic>.from(data));
  }
}
