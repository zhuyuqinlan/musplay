import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../core/network/provider_retry.dart';
import '../../../core/utils/network_toast.dart';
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
/// 加载超过 10 秒视为超时并给出可重试的错误，避免页面长时间停留在加载态。
final videoDetailProvider = FutureProvider.autoDispose
    .family<VideoDetailBundle, VideoDetailQuery>((ref, query) async {
      final reference = parseVideoRouteId(query.routeId);
      if (reference == null) {
        throw const BilibiliApiException('无法识别的视频编号');
      }
      try {
        return await ref
            .watch(videoRepositoryProvider)
            .getVideoDetailBundle(reference, page: query.page)
            .timeout(
              const Duration(seconds: 10),
              onTimeout: () => throw const BilibiliOfflineException(
                BilibiliOfflineException.timeoutMessage,
                isTimeout: true,
              ),
            );
      } on BilibiliOfflineException catch (error) {
        reportNetworkOffline(error);
        rethrow;
      }
    }, retry: appProviderRetry);
