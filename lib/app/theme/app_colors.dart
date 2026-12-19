import 'package:material_ui/material_ui.dart';

/// Musplay 自定义颜色 tokens，通过 [ThemeExtension] 挂载到主题。
///
/// 取值方式：`Theme.of(context).extension<AppColors>()!`。
/// 这些是 Material 3 `ColorScheme` 未覆盖的品牌语义色。
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.accent,
    required this.onAccent,
    required this.sidebar,
    required this.playerBar,
    required this.hover,
    required this.shimmerBase,
    required this.shimmerHighlight,
    required this.success,
    required this.qrDarkModule,
    required this.qrQuietZone,
    required this.gradientStart,
    required this.gradientEnd,
    required this.coverScrim,
    required this.progressBuffered,
  });

  /// 浅色主题：强调色在白底上保持可读。
  static const AppColors light = AppColors(
    accent: Color(0xFF6E56CF),
    onAccent: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF7F5FC),
    playerBar: Color(0xFFFFFFFF),
    hover: Color(0x0A1C1B1F),
    shimmerBase: Color(0x0F1C1B1F),
    shimmerHighlight: Color(0x1A1C1B1F),
    success: Color(0xFF2E7D4F),
    qrDarkModule: Color(0xFF1C1B1F),
    qrQuietZone: Color(0xFFFFFFFF),
    gradientStart: Color(0xFF6E56CF),
    gradientEnd: Color(0xFF3B6FD6),
    coverScrim: Color(0x73000000),
    progressBuffered: Color(0x1F6E56CF),
  );

  /// 深色主题：紫罗兰提亮以抵消暗背景，表面层级略偏冷紫。
  static const AppColors dark = AppColors(
    accent: Color(0xFFBBA8FF),
    onAccent: Color(0xFF2A1E6E),
    sidebar: Color(0xFF131218),
    playerBar: Color(0xFF18171F),
    hover: Color(0x14FFFFFF),
    shimmerBase: Color(0x14FFFFFF),
    shimmerHighlight: Color(0x1FFFFFFF),
    success: Color(0xFF7CD6A3),
    qrDarkModule: Color(0xFF000000),
    qrQuietZone: Color(0xFFFFFFFF),
    gradientStart: Color(0xFF7C63E0),
    gradientEnd: Color(0xFF4480E8),
    coverScrim: Color(0x73000000),
    progressBuffered: Color(0x33BBA8FF),
  );

  /// 品牌强调色（主按钮、选中态、进度条）。
  final Color accent;

  /// 强调色上的前景色。
  final Color onAccent;

  /// 桌面侧边栏背景。
  final Color sidebar;

  /// 桌面播放栏背景。
  final Color playerBar;

  /// 悬停 / 按下叠加层。
  final Color hover;

  /// 骨架屏占位色。
  final Color shimmerBase;
  final Color shimmerHighlight;

  /// 成功状态（登录成功、缓存完成）。
  final Color success;

  /// 二维码前景（深色模块）与静区颜色。
  /// 两种主题下二维码都保持「深色模块 + 白色底」，保证扫码识别率。
  final Color qrDarkModule;
  final Color qrQuietZone;

  /// 品牌渐变的起止色，当前未使用，仅保留供装饰场景按需取用。
  final Color gradientStart;
  final Color gradientEnd;

  /// 封面上叠加文字的黑色遮罩（45%），两种主题一致。
  final Color coverScrim;

  /// 进度条上「已缓冲」段的轨道色（强调色低透明度）。
  final Color progressBuffered;

  /// 当前主题强调色的叠加层（选中底色、图标底色）。
  Color accentSoft() => accent.withValues(alpha: 0.12);

  @override
  AppColors copyWith({
    Color? accent,
    Color? onAccent,
    Color? sidebar,
    Color? playerBar,
    Color? hover,
    Color? shimmerBase,
    Color? shimmerHighlight,
    Color? success,
    Color? qrDarkModule,
    Color? qrQuietZone,
    Color? gradientStart,
    Color? gradientEnd,
    Color? coverScrim,
    Color? progressBuffered,
  }) {
    return AppColors(
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      sidebar: sidebar ?? this.sidebar,
      playerBar: playerBar ?? this.playerBar,
      hover: hover ?? this.hover,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
      success: success ?? this.success,
      qrDarkModule: qrDarkModule ?? this.qrDarkModule,
      qrQuietZone: qrQuietZone ?? this.qrQuietZone,
      gradientStart: gradientStart ?? this.gradientStart,
      gradientEnd: gradientEnd ?? this.gradientEnd,
      coverScrim: coverScrim ?? this.coverScrim,
      progressBuffered: progressBuffered ?? this.progressBuffered,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      playerBar: Color.lerp(playerBar, other.playerBar, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
      success: Color.lerp(success, other.success, t)!,
      qrDarkModule: Color.lerp(qrDarkModule, other.qrDarkModule, t)!,
      qrQuietZone: Color.lerp(qrQuietZone, other.qrQuietZone, t)!,
      gradientStart: Color.lerp(gradientStart, other.gradientStart, t)!,
      gradientEnd: Color.lerp(gradientEnd, other.gradientEnd, t)!,
      coverScrim: Color.lerp(coverScrim, other.coverScrim, t)!,
      progressBuffered: Color.lerp(
        progressBuffered,
        other.progressBuffered,
        t,
      )!,
    );
  }
}

/// 便捷扩展：直接从 [BuildContext] 读取 [AppColors]。
extension AppColorsX on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
