import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/ui/not_markdown_view.dart';

final _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  testWidgets(
    'tapping loaded attachment image opens fullscreen InteractiveViewer dialog',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: NotMarkdownView(
              markdown: '![Sample](/attachments/sample.png)',
              imageLoader: (_) async => _transparentPng,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = tester.widget<GestureDetector>(
        find.ancestor(
          of: find.byType(Image),
          matching: find.byType(GestureDetector),
        ),
      );
      gesture.onTap?.call();
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsNothing);
    },
  );
}
