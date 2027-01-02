import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/markdown_code_block.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets(
    'MarkdownCodeBlock renders language label, copies code, and handles unknown language',
    (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText =
                  (call.arguments as Map<Object?, Object?>)['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.dark(),
          home: const Scaffold(
            body: Column(
              children: [
                MarkdownCodeBlock(
                  code: 'final value = 1;',
                  language: 'dart',
                  enableLigatures: true,
                ),
                MarkdownCodeBlock(
                  code: 'plain text',
                  language: 'unknownlang',
                  enableLigatures: false,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('DART'), findsOneWidget);
      expect(find.text('UNKNOWNLANG'), findsOneWidget);

      await tester.tap(find.byTooltip(AppStrings.copyCodeLabel).first);
      await tester.pump();

      expect(copiedText, 'final value = 1;');
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets('inline code renders inline with JetBrainsMono', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NotTheme.light(),
        home: const Scaffold(
          body: NotMarkdownView(markdown: 'Use `const x = 1` here.'),
        ),
      ),
    );

    final richText = tester.widget<RichText>(
      find.textContaining('const x = 1', findRichText: true),
    );
    final rootSpan = richText.text as TextSpan;
    TextSpan? codeSpan;
    void findSpan(InlineSpan span) {
      if (span is TextSpan) {
        if (span.text == 'const x = 1') {
          codeSpan = span;
          return;
        }
        span.children?.forEach(findSpan);
      }
    }

    findSpan(rootSpan);
    expect(codeSpan?.style?.fontFamily, 'JetBrainsMono');
  });

  testWidgets(
    'skips syntax highlighting for oversized code blocks without throwing',
    (tester) async {
      final oversized = List.filled(2500, 'final x = 1;').join('\n');
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MarkdownCodeBlock(
                code: oversized,
                language: 'dart',
                enableLigatures: true,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('DART'), findsOneWidget);
    },
  );
}
