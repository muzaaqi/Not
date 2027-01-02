import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/diagram_view.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets(
    'wraps markdown in SelectionArea and strips raw HTML blocks and inline HTML',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: 'Hello world\n\n<div><script>alert(1)</script></div>\n\n<img src=x onerror=alert(1)>',
              ),
            ),
          ),
        ),
      );

      expect(find.byType(SelectionArea), findsOneWidget);
      expect(find.textContaining('Hello world'), findsOneWidget);
      expect(find.textContaining('<script>'), findsNothing);
      expect(find.byType(Image), findsNothing);
    },
  );

  testWidgets(
    'renders wide GFM table inside horizontal SingleChildScrollView without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: '''
| ColumnOne | ColumnTwo | ColumnThree | ColumnFour | ColumnFive | ColumnSix |
| --- | --- | --- | --- | --- | --- |
| value-one | value-two | value-three | value-four | value-five | value-six |
''',
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Table), findsOneWidget);
      final horizontalScroll = find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      );
      expect(horizontalScroll, findsOneWidget);
    },
  );

  testWidgets(
    'renders mermaid fences via DiagramView and ignores javascript links',
    (tester) async {
      String? tappedUrl;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: '''
```mermaid
flowchart TD
  A --> B
```

[Bad](javascript:alert(1))
''',
                onExternalLinkTap: (url) => tappedUrl = url,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(DiagramView), findsOneWidget);
      await tester.tap(find.text('Bad'));
      expect(tappedUrl, isNull);
    },
  );

  testWidgets(
    'keeps inline code containing dollar signs as code rather than math',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: NotMarkdownView(markdown: r'Use `$x$` as code.'),
          ),
        ),
      );

      expect(find.byType(Math), findsNothing);
      expect(find.text(r'$x$'), findsOneWidget);
    },
  );

  testWidgets('ensures interactive checkbox tap target is at least 48dp', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: Scaffold(
          body: NotMarkdownView(
            markdown: '- [ ] Accessible task',
            onChecklistToggle: (_) {},
          ),
        ),
      ),
    );

    final checkboxFinder = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.checked == false,
    );
    final size = tester.getSize(checkboxFinder.first);
    expect(size.width, greaterThanOrEqualTo(NotSizes.minTouchTarget));
    expect(size.height, greaterThanOrEqualTo(NotSizes.minTouchTarget));
  });
}
