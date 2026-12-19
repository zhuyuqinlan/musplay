import '../../../data/models/video_detail.dart';
import '../../player/domain/playback_item.dart';

/// 从详情中按分 P 序号解析 cid；未匹配时回退默认 cid。
int resolveCidForPage(VideoDetail detail, int? page) {
  if (page == null) return detail.cid;
  for (final item in detail.pages) {
    if (item.page == page) return item.cid;
  }
  return detail.cid;
}

/// 将详情转为播放队列项（不解析音频流，播放时由协调器按最佳音质解析）。
PlaybackItem playbackItemFromDetail(
  VideoDetail detail, {
  int? page,
  int? favoriteFolderId,
  String? coverPath,
}) {
  return PlaybackItem.fromVideoDetail(
    detail: detail,
    cid: resolveCidForPage(detail, page),
    favoriteFolderId: favoriteFolderId,
    coverPath: coverPath,
  );
}
