import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 缓存任务元数据使用的 SharedPreferences JSON 存储。
class LibraryStore {
  LibraryStore(this._preferences);

  /// 内存回退实现：用于测试中未注入 SharedPreferences 的场景。
  LibraryStore.memory() : _preferences = null;

  /// 旧版本本地「最近播放」存储键（已废弃，启动时清理）。
  static const String legacyRecentKey = 'library.recent';
  static const String cacheTasksKey = 'library.cache_tasks';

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

  Future<void> _removeRaw(String key) async {
    final prefs = _preferences;
    if (prefs == null) {
      _memory.remove(key);
      return;
    }
    await prefs.remove(key);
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

  Map<String, dynamic>? readMap(String key) {
    final raw = _readRaw(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeMap(String key, Map<String, dynamic> value) async {
    try {
      await _writeRaw(key, jsonEncode(value));
    } catch (_) {
      // 本地持久化失败不影响当前会话使用
    }
  }

  Future<void> remove(String key) async {
    try {
      await _removeRaw(key);
    } catch (_) {
      // 忽略删除失败
    }
  }
}
