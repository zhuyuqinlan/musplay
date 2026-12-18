import 'package:shared_preferences/shared_preferences.dart';

import '../domain/playback_position_store.dart';

/// 使用 SharedPreferences 记录每个曲目的最后播放进度（毫秒）。
class SharedPreferencesPlaybackPositionStore implements PlaybackPositionStore {
  SharedPreferencesPlaybackPositionStore(this._preferences);

  final SharedPreferences _preferences;

  static const String _prefix = 'playback.position.';

  @override
  Future<Duration?> load(String itemId) async {
    final milliseconds = _preferences.getInt('$_prefix$itemId');
    if (milliseconds == null || milliseconds <= 0) return null;
    return Duration(milliseconds: milliseconds);
  }

  @override
  Future<void> save(String itemId, Duration position) async {
    await _preferences.setInt('$_prefix$itemId', position.inMilliseconds);
  }

  @override
  Future<void> clear(String itemId) async {
    await _preferences.remove('$_prefix$itemId');
  }
}
