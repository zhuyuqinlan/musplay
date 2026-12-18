import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/utils/bundled_libmpv.dart';

void main() {
  test('findBundledLibmpv 找到随应用分发的 libmpv', () {
    final temp = Directory.systemTemp.createTempSync('musplay_libmpv_test_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final exe = File('${temp.path}/musplay')..createSync();
    expect(findBundledLibmpv(executablePath: exe.path), isNull);

    final libDir = Directory('${temp.path}/lib')..createSync();
    final linuxLib = File('${libDir.path}/libmpv.so.2')..createSync();
    expect(findBundledLibmpv(executablePath: exe.path), linuxLib.path);
  });

  test('findBundledLibmpv 支持 Windows 的 libmpv-2.dll', () {
    final temp = Directory.systemTemp.createTempSync('musplay_libmpv_win_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final exe = File('${temp.path}/musplay.exe')..createSync();
    final dll = File('${temp.path}/libmpv-2.dll')..createSync();
    expect(findBundledLibmpv(executablePath: exe.path), dll.path);
  });
}
