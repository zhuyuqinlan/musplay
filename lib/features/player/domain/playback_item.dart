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

  factory PlaybackItem.fromVideoDetail({
    required VideoDetail detail,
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
      localPath: track.localPath,
      favoriteFolderId: favoriteFolderId ?? track.favoriteFolderId,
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

  /// 补全详情解析出的 cid。
  PlaybackItem withResolvedCid(int resolvedCid) {
    if (resolvedCid <= 0 || resolvedCid == cid) return this;
    final videoKey = bvid.isNotEmpty ? bvid : 'av$aid';
    return PlaybackItem(
      id: '$videoKey:$resolvedCid',
      title: title,
      author: author,
      coverUrl: coverUrl,
      coverPath: coverPath,
      bvid: bvid,
      aid: aid,
      cid: resolvedCid,
      duration: duration,
      localPath: localPath,
      favoriteFolderId: favoriteFolderId,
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
    );
  }
}
