import 'audio_stream.dart';
import 'video_detail.dart';

/// 视频详情与音频流组合结果。
class VideoDetailBundle {
  const VideoDetailBundle({
    required this.detail,
    required this.playUrl,
    required this.selectedCid,
  });

  final VideoDetail detail;
  final PlayUrlResult playUrl;
  final int selectedCid;
}
