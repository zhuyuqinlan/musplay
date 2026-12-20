import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/bilibili_constants.dart';

/// 视频 / 音频封面缩略图（16:9），带请求头、加载占位与失败回退。
class LibraryCover extends StatelessWidget {
  const LibraryCover({
    super.key,
    required this.url,
    this.imagePath,
    this.width = 96,
    this.height = 54,
    this.icon = Icons.music_note_rounded,
  });

  final String url;

  /// 本地缓存的缩略图文件路径；存在时优先于网络地址。
  final String? imagePath;
  final double width;
  final double height;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: width,
      height: height,
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(icon, size: 22, color: colorScheme.onSurfaceVariant),
    );
    final localPath = imagePath;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (width * dpr).round();
    final cacheHeight = (height * dpr).round();
    Widget child;
    if (localPath != null && localPath.isNotEmpty) {
      child = Image.file(
        File(localPath),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (context, error, stackTrace) => placeholder,
      );
    } else if (url.isNotEmpty) {
      child = Image.network(
        url,
        fit: BoxFit.cover,
        headers: BilibiliConstants.streamHeaders,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (context, error, stackTrace) => placeholder,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            color: colorScheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
      );
    } else {
      child = placeholder;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: width, height: height, child: child),
    );
  }
}

/// 曲库列表项：封面 + 标题 + 副标题 + 尾部操作。
class LibraryListTile extends StatelessWidget {
  const LibraryListTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.coverUrl = '',
    this.coverPath,
    this.leading,
    this.leadingIcon,
    this.trailing,
    this.onTap,
    this.selected = false,
  });

  final String title;
  final String subtitle;
  final String coverUrl;
  final String? coverPath;
  final Widget? leading;
  final IconData? leadingIcon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;
    return Material(
      color: selected ? appColors.accentSoft() : Colors.transparent,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        hoverColor: appColors.hover,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppTokens.space1),
              ],
              if (coverUrl.isNotEmpty ||
                  coverPath != null ||
                  leadingIcon == null)
                LibraryCover(url: coverUrl, imagePath: coverPath)
              else
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  child: Icon(
                    leadingIcon,
                    color: colorScheme.onSecondaryContainer,
                    size: 22,
                  ),
                ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: selected ? colorScheme.primary : null,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppTokens.space2),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
