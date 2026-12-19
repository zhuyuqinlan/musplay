/// 搜索候选词高亮片段。
class SearchSuggestionSegment {
  const SearchSuggestionSegment({
    required this.text,
    required this.highlighted,
  });

  final String text;
  final bool highlighted;
}

/// 搜索候选词（来自 Bilibili 官网 suggest 接口）。
class SearchSuggestion {
  const SearchSuggestion({required this.value, required this.segments});

  /// 候选词文本（点击 / 回车后提交的关键词）。
  final String value;

  /// 由接口 `name` 字段解析出的高亮片段。
  final List<SearchSuggestionSegment> segments;

  factory SearchSuggestion.fromJson(Map<String, dynamic> json) {
    final term = (json['term'] ?? '').toString().trim();
    final rawValue = (json['value'] ?? '').toString().trim();
    final value = term.isNotEmpty ? term : rawValue;
    final rawName = (json['name'] ?? '').toString();
    return SearchSuggestion(
      value: value,
      segments: _parseHighlightSegments(rawName.isNotEmpty ? rawName : value),
    );
  }
}

final RegExp _highlightPattern = RegExp(
  r'<em[^>]*>(.*?)</em>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _anyTagPattern = RegExp(r'<[^>]*>');

List<SearchSuggestionSegment> _parseHighlightSegments(String html) {
  final segments = <SearchSuggestionSegment>[];
  var cursor = 0;
  for (final match in _highlightPattern.allMatches(html)) {
    if (match.start > cursor) {
      _addPlainSegment(segments, html.substring(cursor, match.start));
    }
    final highlighted = _unescapeHtml(match.group(1) ?? '');
    if (highlighted.isNotEmpty) {
      segments.add(
        SearchSuggestionSegment(text: highlighted, highlighted: true),
      );
    }
    cursor = match.end;
  }
  if (cursor < html.length) {
    _addPlainSegment(segments, html.substring(cursor));
  }
  if (segments.isEmpty) {
    final plain = _unescapeHtml(html.replaceAll(_anyTagPattern, ''));
    if (plain.isNotEmpty) {
      segments.add(SearchSuggestionSegment(text: plain, highlighted: false));
    }
  }
  return List.unmodifiable(segments);
}

void _addPlainSegment(List<SearchSuggestionSegment> segments, String raw) {
  final text = _unescapeHtml(raw.replaceAll(_anyTagPattern, ''));
  if (text.isEmpty) return;
  segments.add(SearchSuggestionSegment(text: text, highlighted: false));
}

String _unescapeHtml(String input) => input
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'");
