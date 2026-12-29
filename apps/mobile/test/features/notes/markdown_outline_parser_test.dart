import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/notes/data/markdown_outline_parser.dart';

void main() {
  test('extracts headings with levels and monotonic relative offsets', () {
    const markdown = '''
# Title
Intro paragraph
## Section
```bash
# not a heading
```
### Sub
Done
''';
    final headings = parseMarkdownHeadings(markdown);
    expect(headings.length, 3);
    expect(headings[0].level, 1);
    expect(headings[0].text, 'Title');
    expect(headings[1].level, 2);
    expect(headings[1].text, 'Section');
    expect(headings[2].level, 3);
    expect(headings[2].text, 'Sub');
    expect(headings[0].relativeOffset, lessThan(headings[1].relativeOffset));
    expect(headings[1].relativeOffset, lessThan(headings[2].relativeOffset));
  });

  test('returns empty list for blank markdown', () {
    expect(parseMarkdownHeadings('   \n  '), isEmpty);
  });
}
