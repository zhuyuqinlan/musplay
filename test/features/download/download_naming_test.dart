import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/features/download/application/download_naming.dart';

void main() {
  test('下载文件名清理与扩展名推断', () {
    expect(sanitizeFileName('a/b:c*d?"<>|'), 'a_b_c_d_____');
    expect(sanitizeFileName('   '), 'audio');

    AudioStream stream({
      required AudioSource source,
      String codecs = '',
      String mimeType = '',
    }) => AudioStream(
      id: source == AudioSource.flac ? 30251 : 30280,
      qualityLabel: 'x',
      codecs: codecs,
      mimeType: mimeType,
      bandwidth: 1,
      baseUrl: 'https://cdn.example/a',
      backupUrls: const [],
      source: source,
      headers: const {},
    );

    expect(
      downloadFileExtension(
        stream(source: AudioSource.flac, mimeType: 'audio/mp4'),
      ),
      '.flac',
    );
    expect(
      downloadFileExtension(stream(source: AudioSource.dash, codecs: 'mp3')),
      '.mp3',
    );
    expect(
      downloadFileExtension(
        stream(source: AudioSource.dash, mimeType: 'audio/ogg; codecs=opus'),
      ),
      '.ogg',
    );
    expect(
      downloadFileExtension(
        stream(source: AudioSource.dash, mimeType: 'audio/mp4'),
      ),
      '.m4a',
    );

    final track = StoredTrack(
      id: 'a',
      title: '晴天',
      author: '',
      coverUrl: '',
      bvid: 'BV1xx411c7mD',
      aid: 1,
      cid: 2,
      durationMs: 1000,
    );
    final name = downloadFileName(
      track,
      stream(source: AudioSource.dash, mimeType: 'audio/mp4'),
    );
    expect(name, '晴天-x-BV1xx411c7mD.m4a');
  });
}
