import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets('wraps markdown in SelectionArea and strips raw HTML blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: NotMarkdownView(
              markdown: 'Hello world\n\n<div><script>alert(1)</script></div>',
            ),
          ),
        ),
      ),
    );

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.textContaining('Hello world'), findsOneWidget);
    expect(find.textContaining('<script>'), findsNothing);
  });

  testWidgets('renders wide GFM table without overflow on narrow screen', (
    tester,
  ) async {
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
| Col1 | Col2 | Col3 | Col4 | Col5 | Col6 |
| --- | --- | --- | --- | --- | --- |
| a | b | c | d | e | f |
''',
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(Table), findsOneWidget);
  });
}
