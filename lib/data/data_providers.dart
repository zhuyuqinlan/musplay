import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/network_providers.dart';
import '../core/storage/app_paths.dart';
import 'repositories/audio_stream_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/favorites_cache_repository.dart';
import 'repositories/user_content_repository.dart';
import 'repositories/video_repository.dart';
import 'services/auth_api.dart';
import 'services/play_url_api.dart';
import 'services/user_content_api.dart';
import 'services/video_api.dart';

final authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(bilibiliApiClientProvider)),
);

final videoApiProvider = Provider<VideoApi>(
  (ref) => VideoApi(ref.watch(bilibiliApiClientProvider)),
);

final playUrlApiProvider = Provider<PlayUrlApi>(
  (ref) => PlayUrlApi(ref.watch(bilibiliApiClientProvider)),
);

final userContentApiProvider = Provider<UserContentApi>(
  (ref) => UserContentApi(ref.watch(bilibiliApiClientProvider)),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    api: ref.watch(authApiProvider),
    secureStore: ref.watch(secureKeyValueStoreProvider),
  ),
);

final audioStreamRepositoryProvider = Provider<AudioStreamRepository>(
  (ref) => AudioStreamRepository(api: ref.watch(playUrlApiProvider)),
);

final videoRepositoryProvider = Provider<VideoRepository>(
  (ref) => VideoRepository(
    videoApi: ref.watch(videoApiProvider),
    audioStreams: ref.watch(audioStreamRepositoryProvider),
  ),
);

final userContentRepositoryProvider = Provider<UserContentRepository>(
  (ref) => UserContentRepository(api: ref.watch(userContentApiProvider)),
);

final favoritesCacheRepositoryProvider = Provider<FavoritesCacheRepository>((
  ref,
) {
  final repository = FavoritesCacheRepository(
    ref.watch(appStoragePathsProvider),
    ref.watch(dioProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});
