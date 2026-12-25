import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_badge.dart';
import 'package:not_mobile/core/widgets/not_button.dart';
import 'package:not_mobile/core/widgets/not_card.dart';
import 'package:not_mobile/core/widgets/not_progress_bar.dart';

Widget _wrap(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? NotTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('NotButton', () {
    testWidgets('renders all variants with at least 48dp height', (
      tester,
    ) async {
      for (final variant in NotButtonVariant.values) {
        await tester.pumpWidget(
          _wrap(
            NotButton(
              variant: variant,
              label: variant == NotButtonVariant.icon ? null : 'Action',
              icon: LucideIcons.plus,
              semanticLabel: variant == NotButtonVariant.icon ? 'Add' : null,
              onPressed: () {},
            ),
          ),
        );

        final size = tester.getSize(find.byType(NotButton));
        expect(
          size.height,
          greaterThanOrEqualTo(48),
          reason: '$variant height was ${size.height}',
        );
        expect(
          size.width,
          greaterThanOrEqualTo(48),
          reason: '$variant width was ${size.width}',
        );
      }
    });

    testWidgets('fires onPressed when enabled and ignores taps when disabled', (
      tester,
    ) async {
      var tapCount = 0;
      await tester.pumpWidget(
        _wrap(NotButton(label: 'Save', onPressed: () => tapCount++)),
      );

      await tester.tap(find.byType(NotButton));
      await tester.pump();
      expect(tapCount, 1);

      await tester.pumpWidget(_wrap(const NotButton(label: 'Save')));
      await tester.tap(find.byType(NotButton));
      await tester.pump();
      expect(tapCount, 1);
    });

    testWidgets('shows progress indicator and ignores taps while loading', (
      tester,
    ) async {
      var tapCount = 0;
      await tester.pumpWidget(
        _wrap(
          NotButton(
            label: 'Submit',
            isLoading: true,
            onPressed: () => tapCount++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(NotButton));
      await tester.pump();
      expect(tapCount, 0);
    });

    testWidgets(
      'preserves width and full contrast while loading and avoids doubled semantics',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final theme = NotTheme.light();
          await tester.pumpWidget(
            _wrap(
              NotButton(label: 'Submit', onPressed: () {}),
              theme: theme,
            ),
          );
          final idleWidth = tester.getSize(find.byType(NotButton)).width;
          expect(tester.getSemantics(find.byType(NotButton)).label, 'Submit');

          await tester.pumpWidget(
            _wrap(
              NotButton(label: 'Submit', isLoading: true, onPressed: () {}),
              theme: theme,
            ),
          );
          final loadingWidth = tester.getSize(find.byType(NotButton)).width;
          expect(loadingWidth, idleWidth);

          final material = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(NotButton),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(material.color, theme.colorScheme.primary);

          final inkWell = tester.widget<InkWell>(
            find.descendant(
              of: find.byType(NotButton),
              matching: find.byType(InkWell),
            ),
          );
          expect(
            inkWell.focusColor,
            isNot(equals(theme.colorScheme.primary.withValues(alpha: 0.12))),
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('icon variant exposes TalkBack semantics label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrap(
            NotButton(
              variant: NotButtonVariant.icon,
              icon: LucideIcons.search,
              semanticLabel: 'Search items',
              onPressed: () {},
            ),
          ),
        );

        expect(find.bySemanticsLabel('Search items'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });
  });

  group('NotCard', () {
    testWidgets('uses neutral surfaceContainerLow with zero elevation', (
      tester,
    ) async {
      var tapped = false;
      var longPressed = false;
      final theme = NotTheme.light();

      await tester.pumpWidget(
        _wrap(
          NotCard(
            onTap: () => tapped = true,
            onLongPress: () => longPressed = true,
            child: const Text('Card content'),
          ),
          theme: theme,
        ),
      );

      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(NotCard),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, theme.colorScheme.surfaceContainerLow);
      expect(material.elevation, 0);

      await tester.tap(find.byType(NotCard));
      await tester.pump();
      expect(tapped, isTrue);

      await tester.longPress(find.byType(NotCard));
      await tester.pump();
      expect(longPressed, isTrue);
    });
  });

  group('NotBadge', () {
    testWidgets('renders icon and label for status and agent variants', (
      tester,
    ) async {
      for (final variant in NotBadgeVariant.values) {
        await tester.pumpWidget(
          _wrap(
            NotBadge(
              label: variant.name,
              icon: LucideIcons.circleCheck,
              variant: variant,
            ),
          ),
        );

        expect(find.text(variant.name), findsOneWidget);
        expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
      }
    });
  });

  group('NotProgressBar', () {
    testWidgets('clamps values and exposes percentage semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrap(const NotProgressBar(value: -0.2, semanticLabel: 'Progress')),
        );
        expect(tester.getSemantics(find.byType(NotProgressBar)).value, '0%');

        await tester.pumpWidget(
          _wrap(const NotProgressBar(value: 1.4, semanticLabel: 'Progress')),
        );
        await tester.pump();
        expect(tester.getSemantics(find.byType(NotProgressBar)).value, '100%');
      } finally {
        handle.dispose();
      }
    });
  });
}
