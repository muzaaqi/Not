import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_filter_bar.dart';
import 'package:not_mobile/core/widgets/not_input.dart';
import 'package:not_mobile/core/widgets/not_search_bar.dart';
import 'package:not_mobile/core/widgets/not_segmented_control.dart';

Widget _wrap(
  Widget child, {
  ThemeData? theme,
  double width = 400,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: theme ?? NotTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

void main() {
  group('NotInput', () {
    testWidgets(
      'renders visible label above TextField, errorText, and changes',
      (tester) async {
        String? latest;
        await tester.pumpWidget(
          _wrap(
            NotInput(
              label: 'Task title',
              hintText: 'Write summary',
              errorText: 'Title is required',
              onChanged: (value) => latest = value,
            ),
          ),
        );

        final labelOffset = tester.getTopLeft(find.text('Task title'));
        final fieldOffset = tester.getTopLeft(find.byType(TextField));
        expect(labelOffset.dy, lessThan(fieldOffset.dy));
        expect(find.text('Title is required'), findsOneWidget);

        final handle = tester.ensureSemantics();
        try {
          expect(
            tester.getSemantics(find.byType(TextField)).label,
            contains('Task title'),
          );
        } finally {
          handle.dispose();
        }

        await tester.enterText(find.byType(TextField), 'Review PR');
        expect(latest, 'Review PR');
      },
    );
  });

  group('NotSearchBar', () {
    testWidgets('toggles clear button reactively with >= 48dp touch target', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var cleared = false;

      await tester.pumpWidget(
        _wrap(
          NotSearchBar(
            controller: controller,
            hintText: 'Search',
            onClear: () => cleared = true,
          ),
        ),
      );

      expect(find.byIcon(LucideIcons.x), findsNothing);

      await tester.enterText(find.byType(TextField), 'sync');
      await tester.pump();

      final clearFinder = find.byIcon(LucideIcons.x);
      expect(clearFinder, findsOneWidget);
      final clearSize = tester.getSize(find.bySemanticsLabel('Clear search'));
      expect(clearSize.width, greaterThanOrEqualTo(48));
      expect(clearSize.height, greaterThanOrEqualTo(48));

      await tester.tap(clearFinder);
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(cleared, isTrue);
      expect(find.byIcon(LucideIcons.x), findsNothing);
    });
  });

  group('NotFilterBar', () {
    testWidgets('marks selected option semantically and fires onSelected', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        var selected = 'all';
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return _wrap(
                NotFilterBar<String>(
                  selected: selected,
                  onSelected: (value) => setState(() => selected = value),
                  options: const [
                    NotFilterOption(
                      value: 'all',
                      label: 'All',
                      icon: LucideIcons.layers,
                    ),
                    NotFilterOption(
                      value: 'agent',
                      label: 'Agent',
                      icon: LucideIcons.bot,
                    ),
                  ],
                ),
              );
            },
          ),
        );

        final allSemantics = tester.getSemantics(find.text('All'));
        expect(allSemantics.flagsCollection.isSelected, Tristate.isTrue);
        expect(
          find.descendant(
            of: find.byType(NotFilterBar<String>),
            matching: find.byType(AnimatedContainer),
          ),
          findsNothing,
        );

        await tester.tap(find.text('Agent'));
        await tester.pump();
        expect(selected, 'agent');
      } finally {
        handle.dispose();
      }
    });
  });

  group('NotSegmentedControl', () {
    testWidgets('switches selection and fits 360px at 1.3x text scale', (
      tester,
    ) async {
      var selected = 'read';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            return _wrap(
              NotSegmentedControl<String>(
                selected: selected,
                onChanged: (value) => setState(() => selected = value),
                segments: const [
                  NotSegment(
                    value: 'read',
                    label: 'Read',
                    icon: LucideIcons.bookOpen,
                  ),
                  NotSegment(
                    value: 'edit',
                    label: 'Edit',
                    icon: LucideIcons.pencil,
                  ),
                  NotSegment(
                    value: 'source',
                    label: 'Source',
                    icon: LucideIcons.code,
                  ),
                ],
              ),
              width: 360,
              textScale: 1.3,
            );
          },
        ),
      );

      expect(tester.takeException(), isNull);
      final segmentInkWells = find.descendant(
        of: find.byType(NotSegmentedControl<String>),
        matching: find.byType(InkWell),
      );
      expect(segmentInkWells, findsNWidgets(3));
      for (final element in segmentInkWells.evaluate()) {
        expect(element.size!.height, greaterThanOrEqualTo(48));
      }
      expect(
        find.descendant(
          of: find.byType(NotSegmentedControl<String>),
          matching: find.byType(Material),
        ),
        findsWidgets,
      );

      await tester.tap(find.text('Source'));
      await tester.pumpAndSettle();
      expect(selected, 'source');
    });
  });
}
