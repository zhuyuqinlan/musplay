import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library_store.dart';

/// 应用内共享的 [SharedPreferences] 实例，由 `main()` 在启动时注入。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError('sharedPreferencesProvider 必须在 ProviderScope 中覆盖'),
);

/// 本地曲库 / 缓存任务 JSON 存储。
final libraryStoreProvider = Provider<LibraryStore>((ref) {
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    // 清理旧版本遗留的本地「最近播放」记录（现已只保留 Bilibili 历史）。
    if (prefs.containsKey(LibraryStore.legacyRecentKey)) {
      prefs.remove(LibraryStore.legacyRecentKey);
    }
    return LibraryStore(prefs);
  } catch (_) {
    // 独立页面测试可能未注入 SharedPreferences，回退为内存存储。
    return LibraryStore.memory();
  }
});

/// 设置项的本地持久化封装。
///
/// 仅负责读写原始值，不依赖 UI 层类型，便于测试和后续替换存储实现。
class SettingsStore {
  SettingsStore(this._preferences);

  final SharedPreferences _preferences;

  static const String _themeModeKey = 'settings.theme_mode';
  static const String _closeToTrayKey = 'settings.close_to_tray';
  static const String _hiddenFavoriteFoldersKey =
      'settings.hidden_favorite_folders';
  static const String _globalHotkeysKey = 'settings.global_hotkeys';

  /// 读取主题模式原始值，未设置时返回 null。
  String? readThemeMode() => _preferences.getString(_themeModeKey);

  /// 写入主题模式原始值。
  Future<void> writeThemeMode(String value) =>
      _preferences.setString(_themeModeKey, value);

  /// 关闭窗口时最小化到托盘（默认开启）。
  bool readCloseToTray() => _preferences.getBool(_closeToTrayKey) ?? true;

  Future<void> writeCloseToTray(bool value) =>
      _preferences.setBool(_closeToTrayKey, value);

  /// 读取在主页隐藏的 Bilibili 收藏夹 media_id 集合。
  Set<int> readHiddenFavoriteFolderIds() {
    final raw =
        _preferences.getStringList(_hiddenFavoriteFoldersKey) ?? const [];
    return {for (final value in raw) ?int.tryParse(value)};
  }

  /// 写入在主页隐藏的 Bilibili 收藏夹 media_id 集合。
  Future<void> writeHiddenFavoriteFolderIds(Iterable<int> ids) => _preferences
      .setStringList(_hiddenFavoriteFoldersKey, [for (final id in ids) '$id']);

  /// 读取桌面全局快捷键配置 JSON，未设置时返回 null。
  String? readGlobalHotkeysJson() => _preferences.getString(_globalHotkeysKey);

  /// 写入桌面全局快捷键配置 JSON。
  Future<void> writeGlobalHotkeysJson(String value) =>
      _preferences.setString(_globalHotkeysKey, value);

  /// 清除桌面全局快捷键配置。
  Future<void> clearGlobalHotkeys() => _preferences.remove(_globalHotkeysKey);
}

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SettingsStore(ref.watch(sharedPreferencesProvider)),
);
