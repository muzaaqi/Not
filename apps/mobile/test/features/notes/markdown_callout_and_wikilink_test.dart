import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

void main() {
  testWidgets(
    'renders GitHub callouts with icon and label and keeps plain blockquotes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: NotMarkdownView(
                markdown: '''
> [!WARNING]
> Check migrations first

> Plain quote
''',
              ),
            ),
          ),
        ),
      );

      expect(find.text(AppStrings.calloutWarningLabel), findsOneWidget);
      expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
      expect(find.textContaining('Check migrations first'), findsOneWidget);
      expect(find.textContaining('[!WARNING]'), findsNothing);
      expect(find.textContaining('Plain quote'), findsOneWidget);
    },
  );

  testWidgets(
    'supports wiki-link aliases [[Target|Alias]] and plain [[Target]]',
    (tester) async {
      final tapped = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: NotMarkdownView(
              markdown: 'See [[Architecture Doc|Arch]] and [[API Spec]].',
              onWikiLinkTap: tapped.add,
            ),
          ),
        ),
      );

      expect(find.text('Arch'), findsOneWidget);
      expect(find.text('API Spec'), findsOneWidget);

      await tester.tap(find.text('Arch'));
      await tester.tap(find.text('API Spec'));
      expect(tapped, ['Architecture Doc', 'API Spec']);
    },
  );
}
