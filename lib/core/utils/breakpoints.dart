/// 响应式布局断点。
class AppBreakpoints {
  const AppBreakpoints._();

  /// 小于该宽度视为紧凑（移动端）布局。
  static const double compact = 840;

  /// 内容区域最大宽度。
  static const double contentMaxWidth = 1120;

  static bool isCompact(double width) => width < compact;
}
