import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/bilibili_constants.dart';
import '../../../core/utils/error_message.dart';
import '../../../data/models/audio_stream.dart';
import '../../../data/models/json_utils.dart';
import '../../../data/models/video_detail.dart';
import '../../../data/models/video_detail_bundle.dart';
import '../application/video_detail_providers.dart';

/// 视频详情与可用音频流页面。
class VideoDetailPage extends ConsumerWidget {
  const VideoDetailPage({
    super.key,
    required this.routeId,
    this.page,
  });

  final String routeId;
  final int? page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = VideoDetailQuery(routeId, page: page);
    final async = ref.watch(videoDetailProvider(query));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/search');
            }
          },
        ),
        title: Text(
          '视频详情',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(videoDetailProvider(query)),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _DetailError(
          message: errorMessageFor(error),
          onRetry: () => ref.invalidate(videoDetailProvider(query)),
        ),
        data: (bundle) => _DetailBody(
          bundle: bundle,
          routeId: routeId,
          page: page,
        ),
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 46,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 14),
              Text(
                '无法加载视频信息',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.bundle,
    required this.routeId,
    required this.page,
  });

  final VideoDetailBundle bundle;
  final String routeId;
  final int? page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = bundle.detail;
    final streams = bundle.playUrl.audioStreams;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final cover = _DetailCover(url: detail.coverUrl);
                  final info = _DetailInfo(detail: detail);
                  if (!wide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [cover, const SizedBox(height: 18), info],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 340, child: cover),
                      const SizedBox(width: 24),
                      Expanded(child: info),
                    ],
                  );
                },
              ),
              if (detail.pages.length > 1) ...[
                const SizedBox(height: AppTokens.space8),
                _SectionTitle(
                  title: '分 P 选择',
                  subtitle: '共 ${detail.pages.length} 个分 P，切换后将重新解析音频流',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in detail.pages)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: ChoiceChip(
                          label: Text(
                            'P${item.page} · ${item.part.isEmpty ? '分 P ${item.page}' : item.part}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: item.cid == bundle.selectedCid,
                          onSelected: (selected) {
                            if (!selected || item.cid == bundle.selectedCid) {
                              return;
                            }
                            context.pushReplacement(
                              '/video/$routeId?p=${item.page}',
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppTokens.space8),
              _SectionTitle(
                title: '可用音频流',
                subtitle: '按接口实际返回的音质排序，优先展示更高品质音频',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${streams.length} 条',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (streams.isEmpty)
                const _EmptyStreamsCard()
              else
                Column(
                  children: [
                    for (var i = 0; i < streams.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _AudioStreamTile(
                          stream: streams[i],
                          recommended: i == 0,
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '音频流地址有效期约 2 小时，过期后需要重新解析。'
                        '播放、缓冲与自动刷新将在第 3 阶段接入。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailCover extends StatelessWidget {
  const _DetailCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: url.isEmpty
            ? Container(
                color: colorScheme.surfaceContainerHighest,
                child: Icon(
                  Icons.music_video_outlined,
                  size: 40,
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                headers: BilibiliConstants.streamHeaders,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: colorScheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    color: colorScheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _DetailInfo extends StatelessWidget {
  const _DetailInfo({required this.detail});

  final VideoDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          detail.title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            ClipOval(
              child: SizedBox(
                width: 34,
                height: 34,
                child: detail.ownerFace.isEmpty
                    ? Container(
                        color: colorScheme.secondaryContainer,
                        child: Icon(
                          Icons.person_rounded,
                          size: 18,
                          color: colorScheme.onSecondaryContainer,
                        ),
                      )
                    : Image.network(
                        detail.ownerFace,
                        fit: BoxFit.cover,
                        headers: BilibiliConstants.streamHeaders,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: colorScheme.secondaryContainer,
                          child: Icon(
                            Icons.person_rounded,
                            size: 18,
                            color: colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detail.ownerName.isEmpty ? '未知 UP 主' : detail.ownerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'UP 主',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetaPill(
              icon: Icons.play_circle_outline_rounded,
              label: '${_formatCount(detail.viewCount)} 播放',
            ),
            _MetaPill(
              icon: Icons.schedule_rounded,
              label: formatDuration(detail.durationSeconds),
            ),
            _MetaPill(
              icon: Icons.video_library_outlined,
              label: '${detail.pages.length} 个分 P',
            ),
          ],
        ),
        if (detail.description.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            detail.description,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _AudioStreamTile extends StatelessWidget {
  const _AudioStreamTile({required this.stream, required this.recommended});

  final AudioStream stream;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    final icon = switch (stream.source) {
      AudioSource.flac => Icons.graphic_eq_rounded,
      AudioSource.dolby => Icons.surround_sound_rounded,
      AudioSource.dash => Icons.audiotrack_rounded,
    };
    final sourceLabel = switch (stream.source) {
      AudioSource.flac => 'FLAC',
      AudioSource.dolby => 'Dolby',
      AudioSource.dash => 'AAC',
    };
    final details = [
      if (stream.codecs.isNotEmpty) stream.codecs,
      if (stream.mimeType.isNotEmpty) stream.mimeType,
      '候选地址 ${stream.candidates.length} 个',
    ].join(' · ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: recommended
                    ? appColors.accentSoft()
                    : colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Icon(
                icon,
                size: 22,
                color: recommended
                    ? appColors.accent
                    : colorScheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          stream.qualityLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (recommended) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: appColors.accent,
                            borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                          ),
                          child: Text(
                            '推荐',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: appColors.onAccent,
                              fontWeight: FontWeight.w600,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                sourceLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyStreamsCard extends StatelessWidget {
  const _EmptyStreamsCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Row(
          children: [
            Icon(
              Icons.music_off_outlined,
              size: 30,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '该视频未返回可用音频流',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '可能需要登录或相应会员权限，或该视频没有伴音轨道。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCount(int count) {
  if (count >= 100000000) {
    return '${(count / 100000000).toStringAsFixed(1)} 亿';
  }
  if (count >= 10000) {
    return '${(count / 10000).toStringAsFixed(1)} 万';
  }
  return '$count';
}
