import 'dart:io';

/// 查找随应用分发的 libmpv 动态库；不存在时返回 null，由 media_kit 回退到默认查找。
///
/// - Linux：`<可执行文件目录>/lib/libmpv.so.2`（或 `libmpv.so`）
/// - Windows：`<可执行文件目录>/libmpv-2.dll`
String? findBundledLibmpv({String? executablePath}) {
  final executable = executablePath ?? Platform.resolvedExecutable;
  final directory = File(executable).parent.path;
  final candidates = <String>[
    '$directory/lib/libmpv.so.2',
    '$directory/lib/libmpv.so',
    '$directory/libmpv-2.dll',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) return path;
  }
  return null;
}
