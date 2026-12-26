import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/live_markdown_editing_controller.dart';

void _flattenTextSpans(InlineSpan span, List<TextSpan> out) {
  if (span is TextSpan) {
    out.add(span);
    final children = span.children;
    if (children != null) {
      for (final child in children) {
        _flattenTextSpans(child, out);
      }
    }
  }
}

void main() {
  testWidgets(
    'preserves exact 1-to-1 plain text length across headings, inline styles, checklists, wiki links, and mermaid fences',
    (tester) async {
      const sample =
          '# Title\n\nSome **bold** and *italic* and ~~old~~ with `code` and [[Spec]].\n> Quote line\n- [x] Done\n```mermaid\nflowchart TD\nA-->B\n```\n';
      final controller = LiveMarkdownEditingController(text: sample)
        ..selection = const TextSelection.collapsed(offset: 0);
      addTearDown(controller.dispose);

      late TextSpan built;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                built = controller.buildTextSpan(
                  context: context,
                  style: context.textTheme.bodyMedium,
                  withComposing: false,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(built.toPlainText(), sample);
    },
  );

  testWidgets(
    'hides markdown markers on inactive lines and reveals them when cursor enters the line',
    (tester) async {
      const sample = '# Heading\n**Bold** text';
      final controller = LiveMarkdownEditingController(text: sample)
        ..selection = const TextSelection.collapsed(offset: sample.length);
      addTearDown(controller.dispose);

      Future<List<TextSpan>> buildSpans() async {
        late TextSpan built;
        await tester.pumpWidget(
          MaterialApp(
            theme: NotTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  built = controller.buildTextSpan(
                    context: context,
                    style: context.textTheme.bodyMedium,
                    withComposing: false,
                  );
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );
        final out = <TextSpan>[];
        _flattenTextSpans(built, out);
        return out;
      }

      final spansInactiveHeading = await buildSpans();
      final hiddenHeadingMarker = spansInactiveHeading.firstWhere(
        (span) => span.text == '# ',
      );
      expect(hiddenHeadingMarker.style?.color, Colors.transparent);

      controller.selection = const TextSelection.collapsed(offset: 2);
      final spansActiveHeading = await buildSpans();
      final visibleHeadingMarker = spansActiveHeading.firstWhere(
        (span) => span.text == '# ',
      );
      expect(visibleHeadingMarker.style?.color, isNot(Colors.transparent));
    },
  );

  testWidgets(
    'returns plain unstyled span when livePreviewEnabled is false',
    (tester) async {
      const sample = '# Heading\n**Bold**';
      final controller = LiveMarkdownEditingController(text: sample)
        ..livePreviewEnabled = false;
      addTearDown(controller.dispose);

      late TextSpan built;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                built = controller.buildTextSpan(
                  context: context,
                  style: context.textTheme.bodyMedium,
                  withComposing: false,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(built.toPlainText(), sample);
      final out = <TextSpan>[];
      _flattenTextSpans(built, out);
      expect(out.where((s) => s.style?.color == Colors.transparent), isEmpty);
    },
  );
}
