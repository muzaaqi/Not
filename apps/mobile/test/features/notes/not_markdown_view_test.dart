import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/diagram_view.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets(
    'renders GFM headings, strikethrough, task list checkboxes, and tables',
    (tester) async {
      const sample = '''
# Course Notes

This has ~~old text~~ and **bold text**.

- [x] Done item
- [ ] Open item

| Key | Value |
| --- | --- |
| Status | Active |
''';

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(markdown: sample),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Course Notes'), findsOneWidget);
      expect(find.textContaining('old text'), findsOneWidget);
      expect(find.textContaining('Done item'), findsOneWidget);
      expect(find.textContaining('Status'), findsOneWidget);
      expect(find.textContaining('Active'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders fenced mermaid blocks via DiagramView and unknown fenced languages as code blocks',
    (tester) async {
      const sample = '''
```mermaid
flowchart LR
  A[Start] --> B[End]
```

```customlang
hello world
```
''';

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(markdown: sample),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DiagramView), findsOneWidget);
      expect(find.textContaining('hello world'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders [[wiki links]] as tappable chips and invokes onWikiLinkTap with target title',
    (tester) async {
      String? tappedTarget;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: 'See [[Architecture Spec]] for details.',
                onWikiLinkTap: (target) => tappedTarget = target,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Architecture Spec'));
      await tester.pumpAndSettle();
      expect(tappedTarget, 'Architecture Spec');
    },
  );

  testWidgets(
    'does not execute or render raw HTML tags as markup',
    (tester) async {
      const sample = '''
<script>alert(1)</script>

<img src="x" onerror="alert(1)">

[Bad link](javascript:alert(1))
''';
      String? tappedUrl;

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: sample,
                onExternalLinkTap: (url) => tappedUrl = url,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNothing);
      await tester.tap(find.text('Bad link'));
      await tester.pumpAndSettle();
      expect(tappedUrl, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
