import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/markdown_checklist_helper.dart';
import 'package:not_mobile/features/notes/data/markdown_outline_parser.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  test(
    'toggleMarkdownChecklistAt toggles checkboxes and skips fenced code blocks',
    () {
      const sample = '''
```markdown
- [ ] Fake inside code
```
- [ ] First real
- [x] Second real
''';
      final toggledFirst = toggleMarkdownChecklistAt(sample, 0);
      expect(toggledFirst, contains('- [ ] Fake inside code'));
      expect(toggledFirst, contains('- [x] First real'));
      expect(toggledFirst, contains('- [x] Second real'));

      final toggledSecond = toggleMarkdownChecklistAt(toggledFirst, 1);
      expect(toggledSecond, contains('- [x] First real'));
      expect(toggledSecond, contains('- [ ] Second real'));
    },
  );

  test('slugifyMarkdownHeading creates GitHub-style anchors', () {
    expect(slugifyMarkdownHeading('2. API & Auth Setup!'), '2-api-auth-setup');
  });

  testWidgets(
    'invokes onChecklistToggle and onAnchorTap from NotMarkdownView',
    (tester) async {
      int? toggledIndex;
      String? tappedAnchor;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: NotMarkdownView(
              markdown: '- [ ] Task one\n\n[Jump](#api-setup)',
              onChecklistToggle: (index) => toggledIndex = index,
              onAnchorTap: (anchor) => tappedAnchor = anchor,
            ),
          ),
        ),
      );

      final checkboxFinder = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.checked == false,
      );
      await tester.tap(checkboxFinder.first);
      expect(toggledIndex, 0);

      await tester.tap(find.text('Jump'));
      expect(tappedAnchor, 'api-setup');
    },
  );
}
