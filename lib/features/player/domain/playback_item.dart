import '../../../data/models/audio_stream.dart';
import '../../../data/models/local_library.dart';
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
    this.coverPath,
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.duration,
    this.preferredStreamId,
    this.preferredSource,
    this.preferredQualityLabel,
    this.localPath,
    this.favoriteFolderId,
  });

  final String id;
  final String title;
  final String author;
  final String coverUrl;

  /// 本地缓存的缩略图文件路径（如离线收藏夹播放）。
  final String? coverPath;
  final String bvid;
  final int aid;
  final int cid;
  final Duration duration;

  /// 本地音频文件路径；非空时直接从本地播放，不再解析 playurl。
  final String? localPath;

  /// 曲目所属收藏夹 ID，用于把自动缓存音频写入对应收藏夹文件夹。
  final int? favoriteFolderId;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

  /// 用户选择的音质 id（如 30280 / 30251），为空时自动选择最高可用音质。
  final int? preferredStreamId;
  final AudioSource? preferredSource;
  final String? preferredQualityLabel;

  String get qualityLabel => preferredQualityLabel ?? '自动音质';

  /// 返回应用了指定音质偏好的新队列项。
  PlaybackItem withPreferredStream(AudioStream stream) {
    return PlaybackItem(
      id: id,
      title: title,
      author: author,
      coverUrl: coverUrl,
      coverPath: coverPath,
      bvid: bvid,
      aid: aid,
      cid: cid,
      duration: duration,
      preferredStreamId: stream.id,
      preferredSource: stream.source,
      preferredQualityLabel: stream.qualityLabel,
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
    );
  }

  factory PlaybackItem.fromVideoDetail({
    required VideoDetail detail,
    required AudioStream? selectedStream,
    int? cid,
    int? favoriteFolderId,
    String? coverPath,
  }) {
    final targetCid = cid ?? detail.cid;
    final videoKey = detail.bvid.isNotEmpty ? detail.bvid : 'av${detail.aid}';
    return PlaybackItem(
      id: '$videoKey:$targetCid',
      title: detail.title,
      author: detail.ownerName,
      coverUrl: detail.coverUrl,
      coverPath: coverPath,
      bvid: detail.bvid,
      aid: detail.aid,
      cid: targetCid,
      duration: Duration(seconds: detail.durationSeconds),
      preferredStreamId: selectedStream?.id,
      preferredSource: selectedStream?.source,
      preferredQualityLabel: selectedStream?.qualityLabel,
      favoriteFolderId: favoriteFolderId,
    );
  }

  /// 从本地存储的曲目快照恢复，可附带本地缓存的封面文件路径。
  factory PlaybackItem.fromStoredTrack(
    StoredTrack track, {
    String? coverPath,
    int? favoriteFolderId,
  }) {
    return PlaybackItem(
      id: track.id,
      title: track.title,
      author: track.author,
      coverUrl: track.coverUrl,
      coverPath: coverPath,
      bvid: track.bvid,
      aid: track.aid,
      cid: track.cid,
      duration: track.duration,
      preferredStreamId: track.preferredStreamId,
      preferredSource: track.preferredSource,
      preferredQualityLabel: track.preferredQualityLabel,
      localPath: track.localPath,
      favoriteFolderId: favoriteFolderId ?? track.favoriteFolderId,
    );
  }

  /// 转换为可序列化的本地曲目快照。
  StoredTrack toStoredTrack() {
    return StoredTrack(
      id: id,
      title: title,
      author: author,
      coverUrl: coverUrl,
      bvid: bvid,
      aid: aid,
      cid: cid,
      durationMs: duration.inMilliseconds,
      preferredStreamId: preferredStreamId,
      preferredSource: preferredSource,
      preferredQualityLabel: preferredQualityLabel,
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
    );
  }
}
