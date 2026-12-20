import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 统一的应用数据目录：所有由 Musplay 写入的文件都放在同一根目录下。
///
/// ```text
/// <root>/
/// ├── favorites.json              # 收藏夹 / 歌曲列表 / 缩略图 / 音频文件引用
/// └── favorites/
///     ├── <收藏夹 ID>/            # 每个收藏夹单独一个文件夹
///     │   ├── cover_<hash>.jpg    # 收藏夹封面缩略图
///     │   ├── thumb_<hash>.jpg    # 歌曲缩略图
///     │   └── audio_<曲目>.m4a    # 播放时自动缓存的音频文件
///     └── _played/                # 旧版本非收藏夹播放缓存（兼容清理，不再写入）
/// ```
class AppStoragePaths {
  const AppStoragePaths(this.rootDirectory);

  static const String playedFolderKey = '_played';

  final Directory rootDirectory;

  String get rootPath => rootDirectory.path;

  File get favoritesMetadataFile =>
      File('${rootDirectory.path}${Platform.pathSeparator}favorites.json');

  Directory get favoritesDirectory => Directory(
    '${rootDirectory.path}${Platform.pathSeparator}favorites',
  );

  Directory folderDirectory(String folderKey) => Directory(
    '${favoritesDirectory.path}${Platform.pathSeparator}$folderKey',
  );

  Directory get playedFolderDirectory =>
      folderDirectory(playedFolderKey);

  /// 创建根目录与 favorites 目录（同步执行，避免在测试假异步环境中挂起）。
  void ensureDirectories() {
    for (final directory in [rootDirectory, favoritesDirectory]) {
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
    }
  }

  /// 将相对路径（JSON 中保存的形式，使用 `/` 分隔）转为绝对路径。
  String? absolutePath(String? relative) {
    if (relative == null || relative.isEmpty) return null;
    return '$rootPath${Platform.pathSeparator}'
        '${relative.replaceAll('/', Platform.pathSeparator)}';
  }

  /// 将绝对路径转为相对路径；不在数据目录内时返回 null。
  String? relativePath(String? absolute) {
    if (absolute == null || absolute.isEmpty) return null;
    final prefix = '$rootPath${Platform.pathSeparator}';
    if (!absolute.startsWith(prefix)) return null;
    return absolute
        .substring(prefix.length)
        .replaceAll(Platform.pathSeparator, '/');
  }
}

/// 由 `main()` 注入真实应用支持目录；测试中覆盖为临时目录。
final appStoragePathsProvider = Provider<AppStoragePaths>((ref) {
  throw StateError('appStoragePathsProvider 必须在 main() 或测试中覆盖');
});
