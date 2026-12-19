import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../../../core/constants/bilibili_constants.dart';

/// 播放器封面：统一处理占位、加载中、加载失败三种状态。
///
/// 播放栏使用 [AppTokens.coverSm]，全屏播放页使用 [AppTokens.coverXl]；
/// 圆角随尺寸缩放（小 10 / 大 18），保证不同位置观感一致。
class PlayerCover extends StatelessWidget {
  const PlayerCover({
    super.key,
    required this.size,
    this.url,
    this.imagePath,
    this.borderRadius,
    this.iconSize,
  });

  final double size;
  final String? url;

  /// 本地缓存的缩略图文件路径；存在时优先于网络地址。
  final String? imagePath;

  /// 圆角，默认按尺寸自动选择。
  final BorderRadius? borderRadius;

  /// 占位图标尺寸，默认为尺寸的 40%。
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius =
        borderRadius ??
        BorderRadius.circular(
          size <= AppTokens.coverSm ? AppTokens.radiusSm : AppTokens.radiusLg,
        );
    final placeholderIconSize = iconSize ?? size * 0.4;

    Widget placeholder(IconData icon) => Container(
      width: size,
      height: size,
      color: colorScheme.surfaceContainerHighest,
      child: Icon(
        icon,
        size: placeholderIconSize,
        color: colorScheme.onSurfaceVariant,
      ),
    );

    final source = url;
    final localPath = imagePath;
    Widget child;
    if (localPath != null && localPath.isNotEmpty) {
      child = Image.file(
        File(localPath),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) =>
            placeholder(Icons.broken_image_outlined),
      );
    } else if (source != null && source.isNotEmpty) {
      child = Image.network(
        source,
        fit: BoxFit.cover,
        headers: BilibiliConstants.streamHeaders,
        errorBuilder: (context, error, stackTrace) =>
            placeholder(Icons.broken_image_outlined),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            color: colorScheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: placeholderIconSize >= 24
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
          );
        },
      );
    } else {
      child = placeholder(Icons.music_note_rounded);
    }
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}
