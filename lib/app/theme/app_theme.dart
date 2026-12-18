import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_tokens.dart';

/// Musplay 的浅色与深色主题。
class AppTheme {
  const AppTheme._();

  /// 品牌主色种子：低饱和紫罗兰，兼顾浅色与深色背景的可读性。
  static const Color seedColor = Color(0xFF6E56CF);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    final appColors = isDark ? AppColors.dark : AppColors.light;
    final base = ThemeData(
      colorScheme: colorScheme,
      brightness: brightness,
      splashFactory: InkSparkle.splashFactory,
    );

    // 浅色主题以纯白画布衬托卡片层级；深色主题沿用 M3 表面层级。
    final scaffold = isDark ? colorScheme.surface : const Color(0xFFFDFCFB);
    final outline = colorScheme.outlineVariant.withValues(alpha: 0.6);

    RoundedRectangleBorder rounded(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

    return base.copyWith(
      scaffoldBackgroundColor: scaffold,
      extensions: [appColors],
      visualDensity: VisualDensity.standard,
      canvasColor: colorScheme.surfaceContainerLow,
      hoverColor: appColors.hover,
      highlightColor: appColors.hover,
      textTheme: _typography(base.textTheme, colorScheme),
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: outline),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        shape: rounded(AppTokens.radiusMd),
        iconColor: colorScheme.onSurfaceVariant,
        titleTextStyle: base.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: base.textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        backgroundColor: colorScheme.surfaceContainer,
        indicatorColor: colorScheme.secondaryContainer,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => base.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? colorScheme.onSurface
                : colorScheme.onSurfaceVariant,
          ),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          shape: rounded(AppTokens.radiusMd),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          shape: rounded(AppTokens.radiusMd),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          shape: rounded(AppTokens.radiusSm),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppTokens.controlHit, AppTokens.controlHit),
          highlightColor: appColors.hover,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          shape: WidgetStatePropertyAll(rounded(AppTokens.radiusMd)),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space4,
          vertical: AppTokens.space3,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(
          colorScheme.surfaceContainerLow,
        ),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: WidgetStatePropertyAll(appColors.hover),
        side: WidgetStatePropertyAll(BorderSide(color: outline)),
        shape: WidgetStatePropertyAll(rounded(AppTokens.radiusFull)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppTokens.space4),
        ),
        textStyle: WidgetStatePropertyAll(base.textTheme.bodyLarge),
        hintStyle: WidgetStatePropertyAll(
          base.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      searchViewTheme: SearchViewThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        side: BorderSide(color: outline),
        shape: rounded(AppTokens.radiusLg),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: rounded(AppTokens.radiusXl),
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: colorScheme.surfaceContainerLowest,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppTokens.radiusXl),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: rounded(AppTokens.radiusMd),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? colorScheme.inverseSurface
            : const Color(0xFF2A2735),
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
          color: isDark ? colorScheme.onInverseSurface : Colors.white,
        ),
        actionTextColor: isDark ? appColors.accent : appColors.accent,
        shape: rounded(AppTokens.radiusMd),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: isDark ? colorScheme.inverseSurface : const Color(0xFF2A2735),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        textStyle: base.textTheme.bodySmall?.copyWith(
          color: isDark ? colorScheme.onInverseSurface : Colors.white,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: rounded(AppTokens.radiusSm),
        side: BorderSide.none,
        backgroundColor: colorScheme.secondaryContainer,
        labelStyle: base.textTheme.labelMedium?.copyWith(
          color: colorScheme.onSecondaryContainer,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: colorScheme.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
        strokeCap: StrokeCap.round,
      ),
      // 音量滑杆：细轨道 + 小圆点，悬停时圆点放大（M3 默认行为）。
      sliderTheme: SliderThemeData(
        activeTrackColor: colorScheme.primary,
        inactiveTrackColor: colorScheme.surfaceContainerHighest,
        thumbColor: colorScheme.primary,
        overlayColor: appColors.accentSoft(),
        trackHeight: AppTokens.playerProgressHeight,
        trackShape: const RoundedRectSliderTrackShape(),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: AppTokens.radiusXs,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        showValueIndicator: ShowValueIndicator.never,
        padding: EdgeInsets.zero,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(
          colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
        ),
        thickness: const WidgetStatePropertyAll(4),
        radius: const Radius.circular(AppTokens.radiusFull),
      ),
    );
  }

  /// 字体层级：显示级收紧字距并加重，正文保持舒适的行高。
  static TextTheme _typography(TextTheme text, ColorScheme scheme) {
    return text
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          displaySmall: text.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            height: 1.15,
          ),
          headlineLarge: text.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.2,
          ),
          headlineMedium: text.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.25,
          ),
          headlineSmall: text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.3,
          ),
          titleLarge: text.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            height: 1.3,
          ),
          titleMedium: text.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
          titleSmall: text.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          bodyLarge: text.bodyLarge?.copyWith(height: 1.5),
          bodyMedium: text.bodyMedium?.copyWith(height: 1.5),
          bodySmall: text.bodySmall?.copyWith(height: 1.45),
        );
  }
}
