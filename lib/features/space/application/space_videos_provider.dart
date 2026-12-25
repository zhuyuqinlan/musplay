import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/provider_retry.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/user_content.dart';

/// UP 主空间投稿查询（按 mid 缓存，页面离开后释放）。
final spaceVideosProvider = FutureProvider.autoDispose
    .family<SpaceVideoPage, int>((ref, mid) {
      if (mid <= 0) {
        return Future.value(
          const SpaceVideoPage(items: [], page: 1, pageSize: 30, total: 0),
        );
      }
      return ref.read(userContentRepositoryProvider).getSpaceVideos(mid);
    }, retry: appProviderRetry);
