import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/bilibili_constants.dart';
import '../../../core/utils/video_reference.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../data/models/json_utils.dart';
import '../../../data/models/search_suggestion.dart';
import '../../../data/models/video_summary.dart';
import '../application/search_controller.dart';
import '../application/search_state.dart';
import '../application/search_suggestion_controller.dart';
import '../application/search_suggestion_state.dart';

/// 视频搜索页：支持关键词搜索与 BV / AV 号直接解析。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  int _activeIndex = -1;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() {
      if (!_focusNode.hasFocus) _activeIndex = -1;
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 280) {
      ref.read(searchControllerProvider.notifier).loadMore();
    }
  }

  /// 仅展示与当前输入一致且非空的候选词。
  List<SearchSuggestion> _suggestionsFor(SearchSuggestionState state) {
    final query = _inputController.text.trim();
    if (query.isEmpty) return const [];
    if (state is SearchSuggestionLoaded && state.keyword == query) {
      return state.suggestions;
    }
    return const [];
  }

  void _setInputText(String text) {
    _inputController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _submitKeyword(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    ref.read(searchSuggestionControllerProvider.notifier).clear();
    setState(() {
      _activeIndex = -1;
    });
    final reference = parseVideoReference(text);
    if (reference != null) {
      context.push('/video/${reference.routeId}');
      return;
    }
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    ref.read(searchControllerProvider.notifier).search(text);
  }

  void _submit() {
    final suggestions = _suggestionsFor(
      ref.read(searchSuggestionControllerProvider),
    );
    if (_activeIndex >= 0 && _activeIndex < suggestions.length) {
      final keyword = suggestions[_activeIndex].value;
      _setInputText(keyword);
      _submitKeyword(keyword);
      return;
    }
    _submitKeyword(_inputController.text);
  }

  void _selectSuggestion(SearchSuggestion suggestion) {
    _setInputText(suggestion.value);
    _submitKeyword(suggestion.value);
  }

  void _clearInput() {
    _inputController.clear();
    ref.read(searchSuggestionControllerProvider.notifier).clear();
    setState(() {
      _activeIndex = -1;
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final suggestions = _suggestionsFor(
      ref.read(searchSuggestionControllerProvider),
    );
    if (suggestions.isEmpty) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _activeIndex = (_activeIndex + 1) % suggestions.length;
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _activeIndex = _activeIndex <= 0
            ? suggestions.length - 1
            : _activeIndex - 1;
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final step = HardwareKeyboard.instance.isShiftPressed ? -1 : 1;
      setState(() {
        if (_activeIndex < 0) {
          _activeIndex = step > 0 ? 0 : suggestions.length - 1;
        } else {
          _activeIndex =
              (_activeIndex + step + suggestions.length) %
              suggestions.length;
        }
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      FocusScope.of(context).unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final suggestionState = ref.watch(searchSuggestionControllerProvider);
    final suggestions = _suggestionsFor(suggestionState);
    final showSuggestions = _focusNode.hasFocus && suggestions.isNotEmpty;
    final activeIndex = _activeIndex >= 0 && _activeIndex < suggestions.length
        ? _activeIndex
        : -1;
    final panelMaxHeight = math.min(
      360.0,
      math.max(160.0, MediaQuery.sizeOf(context).height * 0.45),
    );

    return PageScaffold(
      title: '搜索',
      subtitle: '搜索 Bilibili 视频，或输入 BV / AV 号直接解析',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _handleKeyEvent,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Row(
                  children: [
                    Expanded(
                      child: SearchBar(
                        controller: _inputController,
                        focusNode: _focusNode,
                        hintText: '搜索视频，或输入 BV / AV 号',
                        leading: const Icon(Icons.search_rounded),
                        trailing: [
                          if (_inputController.text.isNotEmpty)
                            IconButton(
                              tooltip: '清空',
                              onPressed: _clearInput,
                              icon: const Icon(Icons.close_rounded),
                            ),
                        ],
                        onSubmitted: (_) => _submit(),
                        onChanged: (value) {
                          setState(() {
                            _activeIndex = -1;
                          });
                          ref
                              .read(searchSuggestionControllerProvider.notifier)
                              .updateQuery(value);
                        },
                      ),
                    ),
                    const SizedBox(width: AppTokens.space3),
                    FilledButton(onPressed: _submit, child: const Text('搜索')),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppTokens.space5),
                    child: switch (state) {
                      SearchIdle() => const _SearchHint(),
                      SearchLoading() => const _SearchSkeleton(),
                      SearchError(:final message) => _SearchErrorView(
                        message: message,
                        onRetry: () =>
                            ref.read(searchControllerProvider.notifier).retry(),
                      ),
                      SearchLoaded() => _SearchResults(
                        state: state,
                        scrollController: _scrollController,
                      ),
                    },
                  ),
                ),
                if (showSuggestions)
                  Positioned(
                    top: AppTokens.space1,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: TextFieldTapRegion(
                          child: _SuggestionPanel(
                            suggestions: suggestions,
                            activeIndex: activeIndex,
                            maxHeight: panelMaxHeight,
                            onSelect: _selectSuggestion,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bilibili 官网风格搜索候选词下拉面板。
class _SuggestionPanel extends StatelessWidget {
  const _SuggestionPanel({
    required this.suggestions,
    required this.activeIndex,
    required this.maxHeight,
    required this.onSelect,
  });

  final List<SearchSuggestion> suggestions;
  final int activeIndex;
  final double maxHeight;
  final ValueChanged<SearchSuggestion> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    return Material(
      color: colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.space1),
          shrinkWrap: true,
          itemCount: suggestions.length,
          itemBuilder: (context, index) {
            final suggestion = suggestions[index];
            final active = index == activeIndex;
            return Ink(
              color: active
                  ? colorScheme.surfaceContainerHigh
                  : Colors.transparent,
              child: InkWell(
                onTap: () => onSelect(suggestion),
                hoverColor: appColors.hover,
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppTokens.space3),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              style: theme.textTheme.bodyMedium,
                              children: [
                                for (final segment in suggestion.segments)
                                  TextSpan(
                                    text: segment.text,
                                    style: segment.highlighted
                                        ? TextStyle(
                                            color: colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppTokens.radiusXl),
                ),
                child: Icon(
                  Icons.travel_explore_rounded,
                  size: 34,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              Text('搜索 Bilibili 视频', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppTokens.space2),
              Text(
                '输入关键词开始搜索；也可以粘贴视频链接，或直接输入 BV 号 / AV 号解析视频。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppTokens.space5),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                alignment: WrapAlignment.center,
                children: const [
                  _HintChip(icon: Icons.search_rounded, label: '关键词搜索'),
                  _HintChip(icon: Icons.tag_rounded, label: 'BV / AV 号解析'),
                  _HintChip(icon: Icons.link_rounded, label: '视频链接识别'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HintChip extends StatelessWidget {
  const _HintChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space3,
        vertical: AppTokens.space1 + 2,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppTokens.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchSkeleton extends StatelessWidget {
  const _SearchSkeleton();

  @override
  Widget build(BuildContext context) {
    final appColors = context.appColors;
    final base = appColors.shimmerBase;
    Widget bar({required double width, required double height}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView.separated(
          padding: const EdgeInsets.only(bottom: AppTokens.space8),
          itemCount: 5,
          separatorBuilder: (context, index) =>
              const SizedBox(height: AppTokens.space2),
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space2,
              vertical: AppTokens.space3,
            ),
            child: Row(
              children: [
                Container(
                  width: 112,
                  height: 63,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: AppTokens.space4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(width: 260, height: 14),
                      const SizedBox(height: AppTokens.space2),
                      bar(width: 180, height: 14),
                      const SizedBox(height: AppTokens.space3),
                      bar(width: 100, height: 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchErrorView extends StatelessWidget {
  const _SearchErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: AppTokens.space3),
            Text('搜索失败', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppTokens.space2),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppTokens.space4),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({required this.state, required this.scrollController});

  final SearchLoaded state;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final items = state.result.items;

    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 44,
              color: colorScheme.outlineVariant,
            ),
            const SizedBox(height: AppTokens.space3),
            Text('没有找到相关视频', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppTokens.space2),
            Text(
              '换个关键词试试，或直接输入 BV / AV 号。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '“${state.keyword}” · 共 ${state.result.total} 条结果',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (state.loadingMore)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (state.errorMessage != null) ...[
              const SizedBox(height: AppTokens.space2),
              Material(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space3,
                    vertical: AppTokens.space1,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          state.errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(searchControllerProvider.notifier)
                            .loadMore(),
                        child: const Text('重试加载'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppTokens.space2),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.only(bottom: AppTokens.space8),
                itemCount: items.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: AppTokens.space1),
                itemBuilder: (context, index) =>
                    _VideoListItem(video: items[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoListItem extends StatelessWidget {
  const _VideoListItem({required this.video});

  final VideoSummary video;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        hoverColor: appColors.hover,
        highlightColor: appColors.hover,
        onTap: () {
          if (video.bvid.isNotEmpty) {
            context.push('/video/${video.bvid}');
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space2,
            vertical: AppTokens.space2,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 112,
                height: 63,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _CoverImage(url: video.coverUrl),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusXs,
                            ),
                          ),
                          child: Text(
                            formatDuration(video.durationSeconds),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(height: 1.35),
                    ),
                    const SizedBox(height: AppTokens.space1 + 2),
                    Row(
                      children: [
                        Icon(
                          Icons.person_outline_rounded,
                          size: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppTokens.space1),
                        Expanded(
                          child: Text(
                            video.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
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

class _CoverImage extends StatelessWidget {
  const _CoverImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (url.isEmpty) {
      return Container(
        color: colorScheme.surfaceContainerHighest,
        child: Icon(
          Icons.music_video_outlined,
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Image.network(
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
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}
