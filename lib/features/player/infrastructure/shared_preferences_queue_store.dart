import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/audio_stream.dart';
import '../domain/playback_item.dart';
import '../domain/playback_queue_store.dart';
import '../domain/player_state.dart';

/// 使用 SharedPreferences 持久化播放队列（Android 与桌面端共用）。
class SharedPreferencesPlaybackQueueStore implements PlaybackQueueStore {
  SharedPreferencesPlaybackQueueStore(this._preferences);

  final SharedPreferences _preferences;

  static const String _key = 'playback.queue_state';

  @override
  PlaybackQueueSnapshot? load() {
    final raw = _preferences.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final rawItems = decoded['items'];
      if (rawItems is! List) return null;
      final items = <PlaybackItem>[
        for (final item in rawItems) ?_decodeItem(item),
      ];
      if (items.isEmpty) return null;
      final rawIndex = decoded['currentIndex'];
      final currentIndex = rawIndex is int
          ? rawIndex.clamp(0, items.length - 1)
          : 0;
      final rawRepeat = decoded['repeatMode'];
      var repeatMode = PlaybackRepeatMode.off;
      for (final mode in PlaybackRepeatMode.values) {
        if (mode.name == rawRepeat) repeatMode = mode;
      }
      return PlaybackQueueSnapshot(
        items: List.unmodifiable(items),
        currentIndex: currentIndex,
        shuffle: decoded['shuffle'] == true,
        repeatMode: repeatMode,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(PlaybackQueueSnapshot snapshot) async {
    final payload = {
      'version': 1,
      'currentIndex': snapshot.currentIndex,
      'shuffle': snapshot.shuffle,
      'repeatMode': snapshot.repeatMode.name,
      'items': [for (final item in snapshot.items) _encodeItem(item)],
    };
    await _preferences.setString(_key, jsonEncode(payload));
  }

  @override
  Future<void> clear() async {
    await _preferences.remove(_key);
  }

  Map<String, dynamic> _encodeItem(PlaybackItem item) => {
    'id': item.id,
    'title': item.title,
    'author': item.author,
    'coverUrl': item.coverUrl,
    'coverPath': item.coverPath,
    'bvid': item.bvid,
    'aid': item.aid,
    'cid': item.cid,
    'durationMs': item.duration.inMilliseconds,
    'preferredStreamId': item.preferredStreamId,
    'preferredSource': item.preferredSource?.name,
    'preferredQualityLabel': item.preferredQualityLabel,
    'localPath': item.localPath,
    'favoriteFolderId': item.favoriteFolderId,
  };

  PlaybackItem? _decodeItem(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    AudioSource? source;
    final sourceName = json['preferredSource'];
    for (final value in AudioSource.values) {
      if (value.name == sourceName) source = value;
    }
    return PlaybackItem(
      id: id,
      title: json['title'] is String ? json['title'] as String : '未知曲目',
      author: json['author'] is String ? json['author'] as String : '',
      coverUrl: json['coverUrl'] is String ? json['coverUrl'] as String : '',
      coverPath: json['coverPath'] is String
          ? json['coverPath'] as String
          : null,
      bvid: json['bvid'] is String ? json['bvid'] as String : '',
      aid: json['aid'] is int ? json['aid'] as int : 0,
      cid: json['cid'] is int ? json['cid'] as int : 0,
      duration: Duration(
        milliseconds: json['durationMs'] is int ? json['durationMs'] as int : 0,
      ),
      preferredStreamId: json['preferredStreamId'] is int
          ? json['preferredStreamId'] as int
          : null,
      preferredSource: source,
      preferredQualityLabel: json['preferredQualityLabel'] is String
          ? json['preferredQualityLabel'] as String
          : null,
      localPath: json['localPath'] is String
          ? json['localPath'] as String
          : null,
      favoriteFolderId: json['favoriteFolderId'] is int
          ? json['favoriteFolderId'] as int
          : null,
    );
  }
}
