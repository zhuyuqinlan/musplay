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
String downloadFileExtension(AudioStream stream) {
  final codecs = stream.codecs.toLowerCase();
  final mime = stream.mimeType.toLowerCase();
  if (stream.source == AudioSource.flac ||
      codecs.contains('flac') ||
      mime.contains('flac')) {
    return '.flac';
  }
  if (mime.contains('ogg') || codecs.contains('opus') || codecs.contains('vorbis')) {
    return '.ogg';
  }
  if (mime.contains('mpeg') || codecs.contains('mp3')) return '.mp3';
  return '.m4a';
}

/// 生成下载文件名：`曲目标题-音质-bvid.ext`。
String downloadFileName(StoredTrack track, AudioStream stream) {
  final base = sanitizeFileName(
    '${track.title}-${stream.qualityLabel}-${track.bvid.isEmpty ? 'av${track.aid}' : track.bvid}',
  );
  return '$base${downloadFileExtension(stream)}';
}
