import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets(
    'renders inline and block LaTeX math and ignores currency prose',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: r'''
Inline formula: $E = mc^2$

$$
\sum_{i=1}^n i
$$

Price is $5 and $10 or \$100.
''',
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Math), findsNWidgets(2));
      expect(find.textContaining('Price is'), findsOneWidget);
    },
  );

  testWidgets('falls back gracefully to monospace text for malformed LaTeX', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: const Scaffold(
          body: NotMarkdownView(markdown: r'$\invalidcommand{$'),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.textContaining('invalidcommand'), findsOneWidget);
  });

  testWidgets('falls back to monospace text for overly long math expressions', (
    tester,
  ) async {
    final hugeExpr = List.filled(400, 'x+y').join('+');
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: NotMarkdownView(markdown: '\$\$$hugeExpr\$\$'),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsNothing);
  });
}
