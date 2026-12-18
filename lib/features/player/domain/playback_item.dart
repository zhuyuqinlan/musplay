import '../../../data/models/audio_stream.dart';
import '../../../data/models/video_detail.dart';

/// 播放队列中的曲目。
///
/// 队列项只保存视频引用与音质偏好，不保存会过期的音频流 URL；
/// 实际播放时由 [PlaybackCoordinator] 通过仓库解析（必要时强制刷新）。
class PlaybackItem {
  const PlaybackItem({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.duration,
    this.preferredStreamId,
    this.preferredSource,
    this.preferredQualityLabel,
  });

  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final String bvid;
  final int aid;
  final int cid;
  final Duration duration;

  /// 用户选择的音质 id（如 30280 / 30251），为空时自动选择最高可用音质。
  final int? preferredStreamId;
  final AudioSource? preferredSource;
  final String? preferredQualityLabel;

  String get qualityLabel => preferredQualityLabel ?? '自动音质';

  factory PlaybackItem.fromVideoDetail({
    required VideoDetail detail,
    required AudioStream? selectedStream,
    int? cid,
  }) {
    final targetCid = cid ?? detail.cid;
    final videoKey = detail.bvid.isNotEmpty ? detail.bvid : 'av${detail.aid}';
    return PlaybackItem(
      id: '$videoKey:$targetCid',
      title: detail.title,
      author: detail.ownerName,
      coverUrl: detail.coverUrl,
      bvid: detail.bvid,
      aid: detail.aid,
      cid: targetCid,
      duration: Duration(seconds: detail.durationSeconds),
      preferredStreamId: selectedStream?.id,
      preferredSource: selectedStream?.source,
      preferredQualityLabel: selectedStream?.qualityLabel,
    );
  }
}
