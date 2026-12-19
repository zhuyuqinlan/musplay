import 'package:flutter/widgets.dart';

/// Musplay 设计 tokens：间距、圆角、尺寸、动效。
///
/// 与 `docs/design.md` 保持同步，页面与组件统一引用这里的常量，
/// 避免散落的魔法数字。颜色 tokens 见 `app_colors.dart`。
abstract final class AppTokens {
  // ---- 间距（4pt 基准）----
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;
  static const double space10 = 40;
  static const double space12 = 48;

  /// 页面左右内边距（紧凑 / 宽屏）。
  static const double pagePaddingCompact = 16;
  static const double pagePaddingWide = 32;

  // ---- 圆角 ----
  static const double radiusXs = 6;
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;
  static const double radiusFull = 999;

  // ---- 组件尺寸 ----
  static const double sidebarWidth = 232;
  static const double playerBarHeight = 78;

  /// 移动端紧凑播放条高度。
  static const double playerBarHeightCompact = 64;
  static const double controlHit = 44; // 最小可点击区域
  static const double coverSm = 48;
  static const double coverMd = 96;
  static const double coverLg = 160;

  /// 全屏播放页封面边长（上限）。
  static const double coverXl = 320;
  static const double qrSize = 200;

  // ---- 播放器 ----
  /// 播放栏主播放键直径。
  static const double playerPlaySize = 48;

  /// 全屏播放页主播放键直径。
  static const double playerPlaySizeLg = 64;

  /// 进度条轨道高度（播放栏 / 播放页共用）。
  static const double playerProgressHeight = 4;

  /// 窄播放栏顶部细进度条高度。
  static const double playerProgressThin = 2;
  static const double playerProgressThumb = 14;

  /// 音量滑杆宽度（全屏播放页 / 播放栏）。
  static const double playerVolumeWidth = 96;

  /// 桌面播放栏内音量滑杆宽度（为音质选择器与播放顺序按钮预留空间）。
  static const double playerBarVolumeWidth = 80;

  /// 桌面播放队列面板宽度。
  static const double queuePanelWidth = 360;

  /// 移动端队列 Sheet 高度占屏幕比例。
  static const double queueSheetHeightFactor = 0.7;

  /// 播放栏布局分档：≥ 此宽度显示内嵌进度条与音量滑杆。
  static const double playerBarWide = 1040;

  /// 播放栏布局分档：≥ 此宽度保留内嵌进度条（隐藏时间与音量滑杆）。
  static const double playerBarMedium = 760;

  /// 倍速可选项。
  static const List<double> playbackSpeeds = [0.5, 0.75, 1, 1.25, 1.5, 2];

  // ---- 动效时长 ----
  static const Duration durationFast = Duration(milliseconds: 120);
  static const Duration durationBase = Duration(milliseconds: 200);
  static const Duration durationSlow = Duration(milliseconds: 360);

  // ---- 动效曲线 ----
  /// 进入：先快后缓，用于展开、淡入。
  static const Curve curveEnter = Cubic(0.2, 0, 0, 1);

  /// 退出：稍快，不拖沓。
  static const Curve curveExit = Cubic(0.4, 0, 1, 1);

  /// 强调：略带回弹，仅用于播放按钮等关键状态切换。
  static const Curve curveEmphasized = Cubic(0.34, 1.2, 0.64, 1);

  // ---- 阴影（仅浅色主题使用，深色主题以表面层级代替）----
  static const List<BoxShadow> shadowLow = [
    BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const List<BoxShadow> shadowHigh = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8)),
  ];
}
