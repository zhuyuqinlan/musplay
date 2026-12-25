import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../../core/constants/bilibili_constants.dart';
import '../../core/storage/app_paths.dart';
import '../models/json_utils.dart';
import '../models/local_library.dart';
import '../models/user_content.dart';

/// 已缓存的收藏夹分页内容。
class CachedFavoritePage {
  const CachedFavoritePage({
    required this.items,
    required this.hasMore,
    required this.page,
  });

  final List<FavoriteVideo> items;
  final bool hasMore;
  final int page;

  Map<String, dynamic> toJson() => {
    'items': [for (final item in items) item.toJson()],
    'has_more': hasMore,
    'page': page,
  };

  static CachedFavoritePage? fromJson(dynamic json) {
    if (json is! Map) return null;
    final rawItems = json['items'];
    final items = <FavoriteVideo>[];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is Map) {
          items.add(FavoriteVideo.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return CachedFavoritePage(
      items: List.unmodifiable(items),
      hasMore: json['has_more'] == true,
      page: asInt(json['page'], fallback: 1),
    );
  }
}

/// 本地收藏夹快照：收藏夹列表与各收藏夹已加载内容。
class CachedFavorites {
  const CachedFavorites({
    required this.folders,
    required this.pages,
    this.selectedFolderId,
  });

  final List<FavoriteFolder> folders;
  final Map<int, CachedFavoritePage> pages;
  final int? selectedFolderId;

  Map<String, dynamic> toJson() => {
    'folders': [for (final folder in folders) folder.toJson()],
    'selected_folder_id': selectedFolderId,
    'pages': {
      for (final entry in pages.entries) '${entry.key}': entry.value.toJson(),
    },
  };

  static CachedFavorites? fromJson(Map<String, dynamic> json) {
    final rawFolders = json['folders'];
    final folders = <FavoriteFolder>[];
    if (rawFolders is List) {
      for (final item in rawFolders) {
        if (item is Map) {
          folders.add(FavoriteFolder.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final pages = <int, CachedFavoritePage>{};
    final rawPages = json['pages'];
    if (rawPages is Map) {
      for (final entry in rawPages.entries) {
        final mediaId = int.tryParse('${entry.key}');
        if (mediaId == null) continue;
        final page = CachedFavoritePage.fromJson(entry.value);
        if (page != null) pages[mediaId] = page;
      }
    }
    final selectedRaw = json['selected_folder_id'];
    return CachedFavorites(
      folders: List.unmodifiable(folders),
      pages: Map.unmodifiable(pages),
      selectedFolderId: selectedRaw is int ? selectedRaw : null,
    );
  }
}

class _CoverTask {
  _CoverTask.folder(this.folderKey, this.url) : isFolder = true, itemKey = null;

  _CoverTask.item(this.folderKey, this.itemKey, this.url) : isFolder = false;

  final bool isFolder;
  final String folderKey;
  final String? itemKey;
  final String url;
  int generatedBy = 0;

  String get id => '$folderKey|${itemKey ?? 'cover'}|$url';
}

/// 收藏夹本地缓存仓库：使用统一数据目录下的 `favorites.json` 保存收藏夹与
/// 歌曲列表，缩略图和音频文件按收藏夹分目录存放，JSON 只记录相对路径引用。
///
/// ```text
/// <root>/favorites.json
/// <root>/favorites/<收藏夹 ID>/cover_<hash>.<ext>
/// <root>/favorites/<收藏夹 ID>/thumb_<hash>.<ext>
/// <root>/favorites/<收藏夹 ID>/audio_<track>.<ext>
/// ```
class FavoritesCacheRepository {
  FavoritesCacheRepository(this._paths, this._dio) {
    if (!_paths.rootDirectory.existsSync()) {
      _paths.rootDirectory.createSync(recursive: true);
    }
    if (!_paths.favoritesDirectory.existsSync()) {
      _paths.favoritesDirectory.createSync(recursive: true);
    }
  }

  static const int _maxCoverBytes = 2 * 1024 * 1024;
  static const int _maxConcurrentCoverDownloads = 4;

  final AppStoragePaths _paths;
  final Dio _dio;
  final Map<String, String> _coverFileCache = {};
  final Set<String> _scheduledCovers = {};
  final List<_CoverTask> _coverQueue = [];
  int _activeCoverWorkers = 0;
  Completer<void>? _coverIdle;
  bool _disposed = false;
  int _generation = 0;

  /// 读取 `favorites.json` 并解析为内存快照；文件不存在时返回 null。
  CachedFavorites? load() {
    final raw = _readRawJson();
    if (raw == null) return null;
    return _parseSnapshot(raw);
  }

  /// 写入快照到 `favorites.json`，并在后台补齐缺失的缩略图文件。
  Future<void> save(CachedFavorites snapshot) async {
    if (_disposed) return;
    final tasks = _persist(snapshot);
    _enqueueCovers(tasks);
  }

  List<_CoverTask> _persist(CachedFavorites snapshot) {
    final oldRaw = _readRawJson();
    final oldFolders = <int, Map<String, dynamic>>{};
    final oldItems = <String, Map<String, dynamic>>{};
    final oldAudioRefs = <String, String>{};
    if (oldRaw != null) {
      final rawFolders = oldRaw['folders'];
      if (rawFolders is List) {
        for (final entry in rawFolders) {
          if (entry is! Map) continue;
          final map = Map<String, dynamic>.from(entry);
          oldFolders[asInt(map['id'])] = map;
        }
      }
      final rawPages = oldRaw['pages'];
      if (rawPages is Map) {
        for (final entry in rawPages.entries) {
          final folderKey = '${entry.key}';
          final page = entry.value;
          if (page is! Map) continue;
          final rawItems = page['items'];
          if (rawItems is! List) continue;
          for (final item in rawItems) {
            if (item is! Map) continue;
            final map = Map<String, dynamic>.from(item);
            final itemKey = _videoKey(asString(map['bvid']), asInt(map['aid']));
            oldItems['$folderKey|$itemKey'] = map;
          }
        }
      }
      final rawAudioRefs = oldRaw['audio_refs'];
      if (rawAudioRefs is Map) {
        for (final entry in rawAudioRefs.entries) {
          final value = entry.value;
          if (value is String && value.isNotEmpty) {
            oldAudioRefs['${entry.key}'] = value;
          }
        }
      }
    }

    final tasks = <_CoverTask>[];
    final foldersJson = <Map<String, dynamic>>[];
    final pagesJson = <String, dynamic>{};
    final audioRefs = <String, String>{};

    // 保留尚未出现在当前快照中、但文件仍存在的音频引用（例如非收藏夹播放缓存）。
    for (final entry in oldAudioRefs.entries) {
      if (_fileExists(entry.value)) audioRefs[entry.key] = entry.value;
    }

    for (var i = 0; i < snapshot.folders.length; i++) {
      final folder = snapshot.folders[i];
      final folderKey = '${folder.mediaId}';
      final old = oldFolders[folder.mediaId];
      String? coverFile;
      if (old != null &&
          asString(old['cover']) == folder.coverUrl &&
          _fileExists(asString(old['cover_file']))) {
        coverFile = asString(old['cover_file']);
      }
      coverFile ??= _usableRelativePath(folder.coverPath);
      if (coverFile == null && folder.coverUrl.isNotEmpty) {
        tasks.add(_CoverTask.folder(folderKey, folder.coverUrl));
      }
      foldersJson.add({
        'id': folder.mediaId,
        'title': folder.title,
        'media_count': folder.mediaCount,
        'cover': folder.coverUrl,
        'cover_file': ?coverFile,
      });
    }

    for (final entry in snapshot.pages.entries) {
      final folderKey = '${entry.key}';
      final page = entry.value;
      final itemsJson = <Map<String, dynamic>>[];
      final seen = <String>{};
      for (final item in page.items) {
        final itemKey = _videoKey(item.bvid, item.aid);
        if (!seen.add(itemKey)) continue;
        final old = oldItems['$folderKey|$itemKey'];
        String? coverFile;
        if (old != null &&
            asString(old['cover']) == item.coverUrl &&
            _fileExists(asString(old['cover_file']))) {
          coverFile = asString(old['cover_file']);
        }
        coverFile ??= _usableRelativePath(item.coverPath);
        if (coverFile == null && item.coverUrl.isNotEmpty) {
          tasks.add(_CoverTask.item(folderKey, itemKey, item.coverUrl));
        }

        String? audioFile;
        final oldAudio = asString(old?['audio_file']);
        if (_fileExists(oldAudio)) {
          audioFile = oldAudio;
        } else if (_fileExists(oldAudioRefs[itemKey])) {
          audioFile = oldAudioRefs[itemKey];
        } else {
          audioFile = _usableRelativePath(item.audioPath);
        }
        if (audioFile != null) audioRefs[itemKey] = audioFile;

        itemsJson.add({
          'aid': item.aid,
          'bvid': item.bvid,
          'title': item.title,
          'author': item.author,
          'cover': item.coverUrl,
          'duration': item.durationSeconds,
          'cover_file': ?coverFile,
          'audio_file': ?audioFile,
        });
      }
      pagesJson[folderKey] = {
        'page': page.page,
        'has_more': page.hasMore,
        'items': itemsJson,
      };
    }

    final raw = <String, dynamic>{
      'version': 1,
      'saved_at': DateTime.now().millisecondsSinceEpoch,
      'selected_folder_id': snapshot.selectedFolderId,
      'folders': foldersJson,
      'pages': pagesJson,
      'audio_refs': audioRefs,
    };
    _writeRawJson(raw);
    return tasks;
  }

  CachedFavorites _parseSnapshot(Map<String, dynamic> raw) {
    final rawAudioRefs = raw['audio_refs'];
    final audioRefs = <String, String>{};
    if (rawAudioRefs is Map) {
      for (final entry in rawAudioRefs.entries) {
        final relative = entry.value;
        if (relative is String && _fileExists(relative)) {
          audioRefs['${entry.key}'] = relative;
        }
      }
    }

    final folders = <FavoriteFolder>[];
    final rawFolders = raw['folders'];
    if (rawFolders is List) {
      for (final entry in rawFolders) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry);
        final base = FavoriteFolder.fromJson(map);
        final coverRelative = _existingRelative(
          asString(map['cover_file'] ?? map['cover_path']),
        );
        folders.add(
          FavoriteFolder(
            mediaId: base.mediaId,
            title: base.title,
            mediaCount: base.mediaCount,
            coverUrl: base.coverUrl,
            coverPath: _paths.absolutePath(coverRelative),
          ),
        );
      }
    }

    final pages = <int, CachedFavoritePage>{};
    final rawPages = raw['pages'];
    if (rawPages is Map) {
      for (final entry in rawPages.entries) {
        final mediaId = int.tryParse('${entry.key}');
        final pageMap = entry.value;
        if (mediaId == null || pageMap is! Map) continue;
        final items = <FavoriteVideo>[];
        final rawItems = pageMap['items'];
        if (rawItems is List) {
          for (final rawItem in rawItems) {
            if (rawItem is! Map) continue;
            final map = Map<String, dynamic>.from(rawItem);
            final base = FavoriteVideo.fromJson(map);
            final itemKey = _videoKey(base.bvid, base.aid);
            final coverRelative = _existingRelative(
              asString(map['cover_file'] ?? map['cover_path']),
            );
            final rawAudio = asString(map['audio_file']);
            final audioRelative = _existingRelative(
              rawAudio.isNotEmpty ? rawAudio : audioRefs[itemKey],
            );
            items.add(
              FavoriteVideo(
                aid: base.aid,
                bvid: base.bvid,
                title: base.title,
                author: base.author,
                coverUrl: base.coverUrl,
                durationSeconds: base.durationSeconds,
                coverPath: _paths.absolutePath(coverRelative),
                audioPath: _paths.absolutePath(audioRelative),
              ),
            );
          }
        }
        pages[mediaId] = CachedFavoritePage(
          items: List.unmodifiable(items),
          hasMore: pageMap['has_more'] == true,
          page: asInt(pageMap['page'], fallback: 1),
        );
      }
    }

    final selectedRaw = raw['selected_folder_id'];
    return CachedFavorites(
      folders: List.unmodifiable(folders),
      pages: Map.unmodifiable(pages),
      selectedFolderId: selectedRaw is int ? selectedRaw : null,
    );
  }

  /// 记录某首曲目已缓存到本地；同时更新所属收藏夹歌曲条目的 `audio_file`。
  ///
  /// 音频引用 key 带 cid（多 P 视频按分 P 区分）；收藏夹条目仍用旧 key。
  void recordAudioFile(StoredTrack track, String absolutePath) {
    if (_disposed) return;
    final relative = _paths.relativePath(absolutePath);
    if (relative == null || !_fileExists(relative)) return;
    final key = _videoKey(track.bvid, track.aid);
    final cidKey = track.cid > 0 ? _cidVideoKey(key, track.cid) : null;
    final raw = _readRawJson() ?? _emptyRaw();
    final rawAudioRefs = raw['audio_refs'];
    final audioRefs = rawAudioRefs is Map
        ? Map<String, dynamic>.from(rawAudioRefs)
        : <String, dynamic>{};
    if (cidKey != null) {
      audioRefs[cidKey] = relative;
      // 同一视频未带 cid 的旧引用已过期（被按分 P 的引用取代）。
      audioRefs.remove(key);
    } else {
      audioRefs[key] = relative;
    }
    raw['audio_refs'] = audioRefs;

    final pages = raw['pages'];
    if (pages is Map) {
      for (final page in pages.values) {
        if (page is! Map) continue;
        final items = page['items'];
        if (items is! List) continue;
        for (final item in items) {
          if (item is! Map) continue;
          final itemKey = _videoKey(asString(item['bvid']), asInt(item['aid']));
          if (itemKey == key) {
            item['audio_file'] = relative;
          }
        }
      }
    }
    _writeRawJson(raw);
  }

  /// 已缓存的收藏夹 / 歌曲封面绝对路径；文件不存在时返回 null。
  String? coverPathFor({
    required int folderId,
    required String url,
    bool isFolderCover = false,
  }) {
    if (url.isEmpty) return null;
    final relative = _coverRelativePathFor(
      folderKey: '$folderId',
      url: url,
      isFolder: isFolderCover,
    );
    if (!_fileExists(relative)) return null;
    return _paths.absolutePath(relative);
  }

  /// 清除已移出收藏夹视频的本地缓存：收藏夹快照引用、缩略图与音频文件。
  Future<void> clearRemovedVideos({
    required int folderId,
    required Iterable<FavoriteVideo> videos,
  }) async {
    if (_disposed) return;
    final list = videos.toList();
    if (list.isEmpty) return;
    final folderKey = '$folderId';
    final keys = <String>{
      for (final video in list) _videoKey(video.bvid, video.aid),
    };
    final filePaths = <String>{};
    final raw = _readRawJson();
    if (raw != null) {
      final audioRefs = raw['audio_refs'];
      if (audioRefs is Map) {
        for (final key in keys) {
          final relative = asString(audioRefs.remove(key));
          final absolute = _paths.absolutePath(relative);
          if (absolute != null) filePaths.add(absolute);
        }
      }
      final pages = raw['pages'];
      final page = pages is Map ? pages[folderKey] : null;
      final items = page is Map ? page['items'] : null;
      if (items is List) {
        items.removeWhere((item) {
          if (item is! Map) return false;
          final key = _videoKey(asString(item['bvid']), asInt(item['aid']));
          if (!keys.contains(key)) return false;
          for (final field in const ['cover_file', 'audio_file']) {
            final relative = asString(item[field]);
            final absolute = _paths.absolutePath(relative);
            if (absolute != null) filePaths.add(absolute);
          }
          return true;
        });
      }
      _writeRawJson(raw);
    }

    for (final video in list) {
      final coverPath = video.coverPath;
      if (coverPath != null && coverPath.isNotEmpty) {
        filePaths.add(coverPath);
      }
      final audioPath = video.audioPath;
      if (audioPath != null && audioPath.isNotEmpty) {
        filePaths.add(audioPath);
      }
      if (video.coverUrl.isNotEmpty) {
        final relative = _coverRelativePathFor(
          folderKey: folderKey,
          url: video.coverUrl,
          isFolder: false,
        );
        final absolute = _paths.absolutePath(relative);
        if (absolute != null) filePaths.add(absolute);
        _coverFileCache.remove(relative);
      }
    }

    final removedCoverTasks = <String>{};
    _coverQueue.removeWhere((task) {
      final matched =
          !task.isFolder &&
          task.folderKey == folderKey &&
          keys.contains(task.itemKey);
      if (matched) removedCoverTasks.add(task.id);
      return matched;
    });
    for (final id in removedCoverTasks) {
      _scheduledCovers.remove(id);
    }

    for (final path in filePaths) {
      try {
        final file = File(path);
        if (file.existsSync()) await file.delete();
      } catch (_) {
        // 忽略单个文件删除失败
      }
    }
  }

  /// 返回曲目已缓存的本地音频绝对路径；文件不存在时返回 null。
  ///
  /// 提供 [cid] 时只匹配同一分 P 的缓存引用（引用 key 带 cid），避免多 P
  /// 视频的其他分 P 播放到第一个 P 的音频。旧格式无 cid 的引用仅在未提供
  /// cid 或 cid 无法确认时使用。
  String? audioPathFor({String? bvid, int? aid, int? cid}) {
    final key = _videoKey(bvid ?? '', aid ?? 0);
    final cidKey = cid != null && cid > 0 ? _cidVideoKey(key, cid) : null;
    final raw = _readRawJson();
    if (raw == null) return null;
    final audioRefs = raw['audio_refs'];
    if (audioRefs is Map) {
      if (cidKey != null) {
        final relative = asString(audioRefs[cidKey]);
        if (_fileExists(relative)) return _paths.absolutePath(relative);
        return null;
      }
      final relative = asString(audioRefs[key]);
      if (_fileExists(relative)) return _paths.absolutePath(relative);
      // 未指定具体分 P 时（如 cid=0），兼容多 P 按 `:cid...` 记录的音频引用。
      final prefix = '$key:cid';
      for (final entry in audioRefs.entries) {
        if (entry.key.startsWith(prefix) && _fileExists(entry.value)) {
          return _paths.absolutePath(entry.value);
        }
      }
    }
    if (cidKey != null) return null;
    final pages = raw['pages'];
    if (pages is Map) {
      for (final page in pages.values) {
        if (page is! Map) continue;
        final items = page['items'];
        if (items is! List) continue;
        for (final item in items) {
          if (item is! Map) continue;
          if (_videoKey(asString(item['bvid']), asInt(item['aid'])) != key) {
            continue;
          }
          final relative = asString(item['audio_file']);
          if (_fileExists(relative)) return _paths.absolutePath(relative);
        }
      }
    }
    return null;
  }

  /// 查找曲目所属收藏夹 ID。
  int? folderIdForTrack({String? bvid, int? aid}) {
    final key = _videoKey(bvid ?? '', aid ?? 0);
    final raw = _readRawJson();
    if (raw == null) return null;
    final pages = raw['pages'];
    if (pages is! Map) return null;
    for (final entry in pages.entries) {
      final mediaId = int.tryParse('${entry.key}');
      final page = entry.value;
      if (mediaId == null || page is! Map) continue;
      final items = page['items'];
      if (items is! List) continue;
      for (final item in items) {
        if (item is! Map) continue;
        if (_videoKey(asString(item['bvid']), asInt(item['aid'])) == key) {
          return mediaId;
        }
      }
    }
    return null;
  }

  /// 定位缓存音频应写入的收藏夹目录名；旧版本非收藏夹任务回退 `_played`。
  /// 新版缓存任务仅接受 `favoriteFolderId` 非空的收藏夹来源曲目。
  String folderKeyForTrack({String? bvid, int? aid, int? folderId}) {
    if (folderId != null) return '$folderId';
    final found = folderIdForTrack(bvid: bvid, aid: aid);
    return found == null ? AppStoragePaths.playedFolderKey : '$found';
  }

  void _enqueueCovers(List<_CoverTask> tasks) {
    if (tasks.isEmpty) return;
    final generation = _generation;
    for (final task in tasks) {
      if (!_scheduledCovers.add(task.id)) continue;
      if (!_coverQueue.any((queued) => queued.id == task.id)) {
        _coverQueue.add(task);
      }
      // 立即用当前 generation 标记，避免切换后写入旧任务。
      task.generatedBy = generation;
    }
    _drainCoverQueue();
  }

  void _drainCoverQueue() {
    while (!_disposed &&
        _activeCoverWorkers < _maxConcurrentCoverDownloads &&
        _coverQueue.isNotEmpty) {
      final task = _coverQueue.removeAt(0);
      _activeCoverWorkers++;
      unawaited(_runCoverTask(task));
    }
    if (_activeCoverWorkers == 0 && _coverQueue.isEmpty) {
      final idle = _coverIdle;
      if (idle != null && !idle.isCompleted) idle.complete();
      _coverIdle = null;
    }
  }

  Future<void> _runCoverTask(_CoverTask task) async {
    try {
      final relative = await _downloadCover(task);
      if (relative == null || _disposed || task.generatedBy != _generation) {
        return;
      }
      if (!_updateCoverRef(task, relative)) {
        final absolute = _paths.absolutePath(relative);
        if (absolute != null) {
          try {
            final file = File(absolute);
            if (file.existsSync()) file.deleteSync();
          } catch (_) {
            // 忽略过期缩略图删除失败
          }
        }
      }
    } catch (_) {
      // 缩略图缓存失败不影响收藏夹列表
    } finally {
      _scheduledCovers.remove(task.id);
      _activeCoverWorkers--;
      _drainCoverQueue();
    }
  }

  bool _updateCoverRef(_CoverTask task, String relative) {
    final raw = _readRawJson();
    if (raw == null) return false;
    var matched = false;
    if (task.isFolder) {
      final folders = raw['folders'];
      if (folders is List) {
        for (final folder in folders) {
          if (folder is! Map) continue;
          if ('${folder['id']}' == task.folderKey) {
            folder['cover_file'] = relative;
            matched = true;
            break;
          }
        }
      }
    } else {
      final pages = raw['pages'];
      final page = pages is Map ? pages[task.folderKey] : null;
      final items = page is Map ? page['items'] : null;
      if (items is List) {
        for (final item in items) {
          if (item is! Map) continue;
          final key = _videoKey(asString(item['bvid']), asInt(item['aid']));
          if (key == task.itemKey) {
            item['cover_file'] = relative;
            matched = true;
            break;
          }
        }
      }
    }
    if (!matched) return false;
    _writeRawJson(raw);
    return true;
  }

  Future<String?> _downloadCover(_CoverTask task) async {
    final relative = _coverRelativePath(task);
    final cached = _coverFileCache[relative];
    if (cached != null && _fileExists(cached)) return cached;
    final absolute = _paths.absolutePath(relative)!;
    final file = File(absolute);
    if (file.existsSync() && file.lengthSync() > 0) {
      _coverFileCache[relative] = relative;
      return relative;
    }
    try {
      final response = await _dio.get<List<int>>(
        task.url,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          receiveTimeout: const Duration(seconds: 10),
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
          headers: BilibiliConstants.streamHeaders,
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty || bytes.length > _maxCoverBytes) {
        return null;
      }
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      await file.writeAsBytes(bytes, flush: true);
      _coverFileCache[relative] = relative;
      return relative;
    } catch (_) {
      return null;
    }
  }

  String _coverRelativePath(_CoverTask task) => _coverRelativePathFor(
    folderKey: task.folderKey,
    url: task.url,
    isFolder: task.isFolder,
  );

  String _coverRelativePathFor({
    required String folderKey,
    required String url,
    required bool isFolder,
  }) {
    final extension = _coverExtension(url);
    final hash = sha1.convert(utf8.encode(url)).toString();
    final prefix = isFolder ? 'cover' : 'thumb';
    return 'favorites/$folderKey/${prefix}_$hash$extension';
  }

  Future<void> waitForCovers() {
    if (_activeCoverWorkers == 0 && _coverQueue.isEmpty) {
      return Future<void>.value();
    }
    _coverIdle ??= Completer<void>();
    return _coverIdle!.future;
  }

  Future<void> clear() async {
    if (_disposed) return;
    _generation++;
    _coverQueue.clear();
    _scheduledCovers.clear();
    _coverFileCache.clear();
    try {
      final file = _paths.favoritesMetadataFile;
      if (file.existsSync()) await file.delete();
    } catch (_) {}
    try {
      final directory = _paths.favoritesDirectory;
      if (directory.existsSync()) await directory.delete(recursive: true);
      if (!directory.existsSync()) await directory.create(recursive: true);
    } catch (_) {}
    // 等待清理前已开始的缩略图下载收尾（其过期文件写入会因代次变化被丢弃）。
    await waitForCovers();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _coverQueue.clear();
    final idle = _coverIdle;
    if (idle != null && !idle.isCompleted) idle.complete();
    _coverIdle = null;
  }

  Map<String, dynamic>? _readRawJson() {
    try {
      final file = _paths.favoritesMetadataFile;
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  void _writeRawJson(Map<String, dynamic> raw) {
    try {
      final file = _paths.favoritesMetadataFile;
      if (!file.parent.existsSync()) file.parent.createSync(recursive: true);
      final temp = File('${file.path}.tmp');
      temp.writeAsStringSync(jsonEncode(raw), flush: true);
      if (file.existsSync()) file.deleteSync();
      temp.renameSync(file.path);
    } catch (_) {
      // 本地持久化失败不影响当前会话使用
    }
  }

  Map<String, dynamic> _emptyRaw() => {
    'version': 1,
    'saved_at': DateTime.now().millisecondsSinceEpoch,
    'selected_folder_id': null,
    'folders': <dynamic>[],
    'pages': <String, dynamic>{},
    'audio_refs': <String, dynamic>{},
  };

  String? _usableRelativePath(String? absolutePath) {
    final relative = _paths.relativePath(absolutePath);
    return _fileExists(relative) ? relative : null;
  }

  String? _existingRelative(String? relative) {
    return _fileExists(relative) ? relative : null;
  }

  bool _fileExists(String? relative) {
    if (relative == null || relative.isEmpty) return false;
    final absolute = _paths.absolutePath(relative);
    if (absolute == null) return false;
    final file = File(absolute);
    return file.existsSync() && file.lengthSync() > 0;
  }

  String _coverExtension(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    for (final candidate in const ['.jpeg', '.jpg', '.png', '.webp', '.gif']) {
      if (path.endsWith(candidate)) return candidate;
    }
    return '.jpg';
  }

  static String _videoKey(String bvid, int aid) =>
      bvid.isNotEmpty ? bvid : 'av$aid';

  /// 带 cid 的音频引用 key，多 P 视频按分 P 区分本地缓存。
  static String _cidVideoKey(String videoKey, int cid) => '$videoKey:cid$cid';
}
