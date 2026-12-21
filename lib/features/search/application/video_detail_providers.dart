import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/utils/video_reference.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/video_detail_bundle.dart';

/// 视频详情查询参数（路由标识 + 可选分 P）。
class VideoDetailQuery {
  const VideoDetailQuery(this.routeId, {this.page});

  final String routeId;
  final int? page;

  @override
  bool operator ==(Object other) =>
      other is VideoDetailQuery &&
      other.routeId == routeId &&
      other.page == page;

  @override
  int get hashCode => Object.hash(routeId, page);
}

/// 视频详情与可用音频流。
///
/// 加载超过 15 秒视为失败并给出可重试的错误，避免页面永远停留在加载态。
final videoDetailProvider = FutureProvider.autoDispose
    .family<VideoDetailBundle, VideoDetailQuery>((ref, query) async {
      final reference = parseVideoRouteId(query.routeId);
      if (reference == null) {
        throw const BilibiliApiException('无法识别的视频编号');
      }
      return ref
          .watch(videoRepositoryProvider)
          .getVideoDetailBundle(reference, page: query.page)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw const BilibiliApiException(
              '加载超时，请检查网络后重试',
            ),
          );
    });
