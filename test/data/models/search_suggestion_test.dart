import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/search_suggestion.dart';

void main() {
  test('解析候选词高亮标签与文本片段', () {
    final suggestion = SearchSuggestion.fromJson({
      'value': '周杰伦歌曲全集',
      'term': '周杰伦歌曲全集',
      'name': '<em class="suggest_high_light">周杰伦</em>歌曲全集',
    });

    expect(suggestion.value, '周杰伦歌曲全集');
    expect(suggestion.segments, hasLength(2));
    expect(suggestion.segments[0].text, '周杰伦');
    expect(suggestion.segments[0].highlighted, isTrue);
    expect(suggestion.segments[1].text, '歌曲全集');
    expect(suggestion.segments[1].highlighted, isFalse);
  });

  test('候选词 name 缺失时回退纯文本，且解码基础 HTML 实体', () {
    final suggestion = SearchSuggestion.fromJson({
      'term': 'A & B',
      'name': '<em> A &amp; B </em>',
    });

    expect(suggestion.value, 'A & B');
    expect(suggestion.segments, hasLength(1));
    expect(suggestion.segments.single.text, ' A & B ');
    expect(suggestion.segments.single.highlighted, isTrue);

    final plain = SearchSuggestion.fromJson({'term': '晴天'});
    expect(plain.value, '晴天');
    expect(plain.segments.single.text, '晴天');
    expect(plain.segments.single.highlighted, isFalse);
  });
}
