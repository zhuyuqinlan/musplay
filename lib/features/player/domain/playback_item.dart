import '../../../data/models/local_library.dart';
import '../../../data/models/user_content.dart';
import '../../../data/models/video_detail.dart';

/// 播放队列中的曲目。
///
/// 队列项只保存视频引用与本地缓存信息，不保存会过期的音频流 URL；
/// 实际播放时由 [PlaybackCoordinator] 通过仓库解析最佳音质并按需刷新。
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
    this.localPath,
    this.favoriteFolderId,
    this.pageNo,
    this.pageTitle,
    this.pageCount,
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

  /// 多 P 视频的分 P 序号（P1 起）；单 P 视频为 null。
  final int? pageNo;

  /// 多 P 视频的分 P 标题；单 P 视频为 null。
  final String? pageTitle;

  /// 多 P 视频的分 P 总数；单 P 视频为 null。缓存聚合进度展示用。
  final int? pageCount;

  /// 多 P 视频的分组键：同一视频的所有分 P 相同，用于队列分组展示。
  String? get groupKey =>
      pageNo == null ? null : (bvid.isNotEmpty ? bvid : 'av$aid');

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

  factory PlaybackItem.fromVideoDetail({
    required VideoDetail detail,
    int? cid,
    int? favoriteFolderId,
    String? coverPath,
    VideoPage? pageInfo,
  }) {
    final targetCid = cid ?? detail.cid;
    final videoKey = detail.bvid.isNotEmpty ? detail.bvid : 'av${detail.aid}';
    final isMultiPage = detail.pages.length > 1;
    // 多 P 时按 cid 匹配分 P，时长取分 P 自身时长而非整片总时长。
    final matchedPage = isMultiPage
        ? (pageInfo ??
              detail.pages.where((p) => p.cid == targetCid).firstOrNull)
        : null;
    final pageDuration = matchedPage?.durationSeconds ?? 0;
    return PlaybackItem(
      id: '$videoKey:$targetCid',
      title: detail.title,
      author: detail.ownerName,
      coverUrl: detail.coverUrl,
      coverPath: coverPath,
      bvid: detail.bvid,
      aid: detail.aid,
      cid: targetCid,
      duration: Duration(
        seconds: pageDuration > 0 ? pageDuration : detail.durationSeconds,
      ),
      favoriteFolderId: favoriteFolderId,
      // 仅多 P 视频携带分 P 信息，队列按文件夹分组展示。
      pageNo: isMultiPage
          ? (matchedPage?.page ??
                [
                  for (final p in detail.pages)
                    if (p.cid == targetCid) p.page,
                ].firstOrNull)
          : null,
      pageTitle: isMultiPage ? matchedPage?.part : null,
      pageCount: isMultiPage ? detail.pages.length : null,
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
      localPath: track.localPath,
      favoriteFolderId: favoriteFolderId ?? track.favoriteFolderId,
      pageNo: track.pageNo,
      pageCount: track.pageCount,
      pageTitle: track.pageTitle,
    );
  }

  /// 从收藏夹条目构造队列项；不触发网络请求。
  ///
  /// 未缓存曲目使用 `cid = 0`，播放时再按需解析详情补全 cid。
  factory PlaybackItem.fromFavoriteVideo(
    FavoriteVideo video, {
    int? favoriteFolderId,
    String? localPath,
    int cid = 0,
  }) {
    final videoKey = video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';
    return PlaybackItem(
      id: '$videoKey:$cid',
      title: video.title.isEmpty ? '未命名视频' : video.title,
      author: video.author,
      coverUrl: video.coverUrl,
      coverPath: video.coverPath,
      bvid: video.bvid,
      aid: video.aid,
      cid: cid,
      duration: Duration(
        seconds: video.durationSeconds < 0 ? 0 : video.durationSeconds,
      ),
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
    );
  }

  /// 补全详情解析出的 cid；多 P 视频可附带分 P 信息与分 P 总数。
  PlaybackItem withResolvedCid(
    int resolvedCid, {
    VideoPage? pageInfo,
    int? pageCount,
  }) {
    if (resolvedCid <= 0 || resolvedCid == cid) {
      if (pageCount == null && pageInfo == null) return this;
    }
    final videoKey = bvid.isNotEmpty ? bvid : 'av$aid';
    // 多 P 视频补全详情时，用分 P 自身时长替换整片总时长（否则系统媒体
    // 卡片会显示整个视频的长度）。
    final pageDuration = pageInfo?.durationSeconds ?? 0;
    return PlaybackItem(
      id: '$videoKey:$resolvedCid',
      title: title,
      author: author,
      coverUrl: coverUrl,
      coverPath: coverPath,
      bvid: bvid,
      aid: aid,
      cid: resolvedCid,
      duration: pageDuration > 0 ? Duration(seconds: pageDuration) : duration,
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
      pageNo: pageInfo?.page ?? pageNo,
      pageTitle: pageInfo?.part ?? pageTitle,
      pageCount: pageCount ?? this.pageCount,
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
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
      pageNo: pageNo,
      pageCount: pageCount,
      pageTitle: pageTitle,
    );
  }
}
