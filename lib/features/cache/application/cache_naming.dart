import '../../../data/models/audio_stream.dart';
import '../../../data/models/local_library.dart';

/// 清理文件名中的非法字符，便于跨平台保存。
String sanitizeFileName(String input) {
  final cleaned = input
      .trim()
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
      .replaceAll(RegExp(r'\s+'), '_');
  return cleaned.isEmpty ? 'audio' : cleaned;
}

/// 根据音频流来源推断本地文件扩展名。
String cacheFileExtension(AudioStream stream) {
  final codecs = stream.codecs.toLowerCase();
  final mime = stream.mimeType.toLowerCase();
  if (stream.source == AudioSource.flac ||
      codecs.contains('flac') ||
      mime.contains('flac')) {
    return '.flac';
  }
  if (mime.contains('ogg') ||
      codecs.contains('opus') ||
      codecs.contains('vorbis')) {
    return '.ogg';
  }
  if (mime.contains('mpeg') || codecs.contains('mp3')) return '.mp3';
  return '.m4a';
}

/// 生成缓存文件名：`曲目标题-音质-bvid.ext`。
String cacheFileName(StoredTrack track, AudioStream stream) {
  final base = sanitizeFileName(
    '${track.title}-${stream.qualityLabel}-${track.bvid.isEmpty ? 'av${track.aid}' : track.bvid}',
  );
  return '$base${cacheFileExtension(stream)}';
}

/// 自动缓存音频文件名：`audio_<曲目ID>_<音质 ID>.<ext>`。
///
/// 多 P 视频的曲目 ID 含 cid（`bvid:cid`），各分 P 的缓存文件天然独立。
String autoCacheAudioFileName(StoredTrack track, AudioStream stream) {
  final base = sanitizeFileName('${track.id}_${stream.id}');
  return 'audio_$base${cacheFileExtension(stream)}';
}
