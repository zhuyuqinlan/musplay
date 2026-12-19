import '../../../core/utils/video_reference.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/video_detail.dart';
import '../../../data/models/video_detail_bundle.dart';
import '../../../data/repositories/audio_stream_repository.dart';
import '../../../data/repositories/video_repository.dart';
import '../../player/domain/playback_item.dart';

/// 根据 BV / AV 号与可选分 P 解析可播放队列项（自动解析音频流）。
Future<PlaybackItem> resolvePlayableEntry({
  required VideoRepository videoRepository,
  required AudioStreamRepository audioStreams,
  String? bvid,
  int? aid,
  int? page,
}) async {
  final reference = VideoReference(
    bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
    aid: aid != null && aid > 0 ? aid : null,
  );
  if (!reference.isValid) {
    throw StateError('缺少有效的视频标识');
  }
  final detail = await videoRepository.getVideoDetail(
    bvid: reference.bvid,
    aid: reference.aid,
  );
  final cid = resolveCidForPage(detail, page);
  final playUrl = await audioStreams.resolve(
    bvid: detail.bvid,
    aid: detail.aid,
    cid: cid,
  );
  return PlaybackItem.fromVideoDetail(
    detail: detail,
    selectedStream: playUrl.bestAudio,
    cid: cid,
  );
}

/// 获取详情与音频流组合结果（用于展示或加入队列）。
Future<VideoDetailBundle> loadEntryBundle({
  required VideoRepository videoRepository,
  String? bvid,
  int? aid,
  int? page,
}) {
  final reference = VideoReference(
    bvid: bvid != null && bvid.isNotEmpty ? bvid : null,
    aid: aid != null && aid > 0 ? aid : null,
  );
  if (!reference.isValid) {
    throw StateError('缺少有效的视频标识');
  }
  return videoRepository.getVideoDetailBundle(reference, page: page);
}

/// 从详情中按分 P 序号解析 cid；未匹配时回退默认 cid。
int resolveCidForPage(VideoDetail detail, int? page) {
  if (page == null) return detail.cid;
  for (final item in detail.pages) {
    if (item.page == page) return item.cid;
  }
  return detail.cid;
}

/// 将详情与选中的音频流转为本地快照（用于歌单 / 收藏）。
PlaybackItem playbackItemFromDetail(
  VideoDetail detail, {
  AudioStream? stream,
  int? page,
  int? favoriteFolderId,
}) {
  return PlaybackItem.fromVideoDetail(
    detail: detail,
    selectedStream: stream,
    cid: resolveCidForPage(detail, page),
    favoriteFolderId: favoriteFolderId,
  );
}
