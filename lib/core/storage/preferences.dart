import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用内共享的 [SharedPreferences] 实例，由 `main()` 在启动时注入。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError('sharedPreferencesProvider 必须在 ProviderScope 中覆盖'),
);

/// 设置项的本地持久化封装。
///
/// 仅负责读写原始值，不依赖 UI 层类型，便于测试和后续替换存储实现。
class SettingsStore {
  SettingsStore(this._preferences);

  final SharedPreferences _preferences;

  static const String _themeModeKey = 'settings.theme_mode';

  /// 读取主题模式原始值，未设置时返回 null。
  String? readThemeMode() => _preferences.getString(_themeModeKey);

  /// 写入主题模式原始值。
  Future<void> writeThemeMode(String value) =>
      _preferences.setString(_themeModeKey, value);
}

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SettingsStore(ref.watch(sharedPreferencesProvider)),
);
