import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 本地曲库 / 下载任务使用的 SharedPreferences JSON 存储。
class LibraryStore {
  LibraryStore(this._preferences);

  /// 内存回退实现：用于测试中未注入 SharedPreferences 的场景。
  LibraryStore.memory() : _preferences = null;

  static const String playlistsKey = 'library.playlists';
  static const String favoritesKey = 'library.favorites';
  static const String recentKey = 'library.recent';
  static const String localTracksKey = 'library.local_tracks';
  static const String downloadsKey = 'library.downloads';

  final SharedPreferences? _preferences;
  final Map<String, String> _memory = {};

  String? _readRaw(String key) => _preferences?.getString(key) ?? _memory[key];

  Future<void> _writeRaw(String key, String value) async {
    final prefs = _preferences;
    if (prefs == null) {
      _memory[key] = value;
      return;
    }
    await prefs.setString(key, value);
  }

  List<Map<String, dynamic>> readList(String key) {
    final raw = _readRaw(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> writeList(String key, List<Map<String, dynamic>> items) async {
    try {
      await _writeRaw(key, jsonEncode(items));
    } catch (_) {
      // 本地持久化失败不影响当前会话使用
    }
  }
}
