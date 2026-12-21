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

/// 从详情中按 cid 解析分 P 序号；未匹配时返回 null。
int? resolvePageForCid(VideoDetail detail, int? cid) {
  if (cid == null || cid <= 0) return null;
  for (final item in detail.pages) {
    if (item.cid == cid) return item.page;
  }
  return null;
}

/// 将详情转为播放队列项（不解析音频流，播放时由协调器按最佳音质解析）。
///
/// 已知目标分 P 的 cid 时直接使用（如历史记录），避免多 P 视频总是落到第一个 P。
PlaybackItem playbackItemFromDetail(
  VideoDetail detail, {
  int? page,
  int? cid,
  int? favoriteFolderId,
  String? coverPath,
}) {
  return PlaybackItem.fromVideoDetail(
    detail: detail,
    cid: resolveCidForPage(detail, page ?? resolvePageForCid(detail, cid)),
    favoriteFolderId: favoriteFolderId,
    coverPath: coverPath,
  );
}
