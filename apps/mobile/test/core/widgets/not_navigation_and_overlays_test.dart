import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_bottom_sheet.dart';
import 'package:not_mobile/core/widgets/not_card.dart';
import 'package:not_mobile/core/widgets/not_empty_state.dart';
import 'package:not_mobile/core/widgets/not_floating_nav.dart';

void main() {
  group('NotFloatingNav', () {
    testWidgets(
      'renders icon above label inside pill with detached >= 48dp add button and fits 360px at 1.3x',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          var selectedIndex = 0;
          var addPressed = 0;

          await tester.pumpWidget(
            MaterialApp(
              theme: NotTheme.light(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(1.3),
                  disableAnimations: true,
                ),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return Scaffold(
                      body: const SizedBox.expand(),
                      bottomNavigationBar: Padding(
                        padding: const EdgeInsets.all(NotSpacing.lg),
                        child: NotFloatingNav(
                          selectedIndex: selectedIndex,
                          onSelect: (index) =>
                              setState(() => selectedIndex = index),
                          onAddPressed: () => addPressed++,
                          addSemanticLabel: 'Quick capture',
                          destinations: const [
                            NotNavDestination(
                              label: 'Projects',
                              icon: LucideIcons.folderKanban,
                            ),
                            NotNavDestination(
                              label: 'Active',
                              icon: LucideIcons.listTodo,
                            ),
                            NotNavDestination(
                              label: 'Notes',
                              icon: LucideIcons.notebookPen,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          expect(
            find.descendant(
              of: find.byType(NotFloatingNav),
              matching: find.byType(Material),
            ),
            findsAtLeastNWidgets(2),
          );
          expect(
            find.descendant(
              of: find.byType(NotFloatingNav),
              matching: find.byType(AnimatedContainer),
            ),
            findsNothing,
          );

          final projectsIconTop = tester.getTopLeft(
            find.byIcon(LucideIcons.folderKanban),
          );
          final projectsLabelTop = tester.getTopLeft(find.text('Projects'));
          expect(projectsIconTop.dy, lessThan(projectsLabelTop.dy));

          final addFinder = find.bySemanticsLabel('Quick capture');
          expect(addFinder, findsOneWidget);
          final addSize = tester.getSize(addFinder);
          expect(addSize.width, greaterThanOrEqualTo(48));
          expect(addSize.height, greaterThanOrEqualTo(48));

          await tester.tap(find.text('Notes'));
          await tester.pump();
          expect(selectedIndex, 2);

          await tester.tap(addFinder);
          await tester.pump();
          expect(addPressed, 1);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'aligns active tab pill with equal top, bottom, and left inset',
      (tester) async {
        final theme = NotTheme.light();
        final notColors = theme.extension<NotColors>()!;

        for (final scale in [1.0, 1.3]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: MediaQueryData(
                  size: const Size(360, 800),
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: const SizedBox.expand(),
                  bottomNavigationBar: Padding(
                    padding: const EdgeInsets.all(NotSpacing.lg),
                    child: NotFloatingNav(
                      selectedIndex: 0,
                      onSelect: (_) {},
                      onAddPressed: () {},
                      addSemanticLabel: 'Quick capture',
                      destinations: const [
                        NotNavDestination(
                          label: 'Projects',
                          icon: LucideIcons.folderKanban,
                        ),
                        NotNavDestination(
                          label: 'Active',
                          icon: LucideIcons.listTodo,
                        ),
                        NotNavDestination(
                          label: 'Notes',
                          icon: LucideIcons.notebookPen,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);

          final outerFinder = find.descendant(
            of: find.byType(NotFloatingNav),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Material &&
                  widget.color == theme.colorScheme.surfaceContainerLow,
            ),
          );
          final activeFinder = find.descendant(
            of: find.byType(NotFloatingNav),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Material && widget.color == notColors.primarySoft,
            ),
          );

          expect(outerFinder, findsOneWidget);
          expect(activeFinder, findsOneWidget);

          final outerRect = tester.getRect(outerFinder);
          final activeRect = tester.getRect(activeFinder);

          expect(
            activeRect.left - outerRect.left,
            closeTo(NotSpacing.xs, 0.5),
            reason: 'left inset at scale $scale',
          );
          expect(
            activeRect.top - outerRect.top,
            closeTo(NotSpacing.xs, 0.5),
            reason: 'top inset at scale $scale',
          );
          expect(
            outerRect.bottom - activeRect.bottom,
            closeTo(NotSpacing.xs, 0.5),
            reason: 'bottom inset at scale $scale',
          );
        }
      },
    );
  });

  group('NotEmptyState', () {
    testWidgets('renders centered without NotCard wrapper and fires action', (
      tester,
    ) async {
      var acted = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: NotEmptyState(
              icon: LucideIcons.folderPlus,
              title: 'No projects yet',
              description: 'Create your first project to organize work.',
              actionLabel: 'Create project',
              onAction: () => acted = true,
            ),
          ),
        ),
      );

      expect(find.byType(NotCard), findsNothing);
      final iconTop = tester.getTopLeft(find.byIcon(LucideIcons.folderPlus));
      final titleTop = tester.getTopLeft(find.text('No projects yet'));
      expect(iconTop.dy, lessThan(titleTop.dy));

      await tester.tap(find.text('Create project'));
      await tester.pump();
      expect(acted, isTrue);
    });
  });

  group('showNotBottomSheet', () {
    testWidgets(
      'opens with title, child, keyboard viewInsets padding, and pops',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: NotTheme.light(),
            builder: (context, child) {
              return MediaQuery(
                data: const MediaQueryData(
                  size: Size(400, 800),
                  viewInsets: EdgeInsets.only(bottom: 240),
                ),
                child: child!,
              );
            },
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return TextButton(
                    onPressed: () {
                      showNotBottomSheet<void>(
                        context: context,
                        title: 'Quick capture',
                        builder: (sheetContext) {
                          return const Text('Sheet form body');
                        },
                      );
                    },
                    child: const Text('Open sheet'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open sheet'));
        await tester.pumpAndSettle();

        expect(find.text('Quick capture'), findsOneWidget);
        expect(find.text('Sheet form body'), findsOneWidget);

        final titleWidget = tester.widget<Text>(find.text('Quick capture'));
        expect(titleWidget.style?.fontFamily, 'PlusJakartaSans');

        final paddingFinder = find.ancestor(
          of: find.byType(NotBottomSheetFrame),
          matching: find.byType(Padding),
        );
        final hasKeyboardInset = tester
            .widgetList<Padding>(paddingFinder)
            .any(
              (widget) =>
                  widget.padding.resolve(TextDirection.ltr).bottom >= 240,
            );
        expect(hasKeyboardInset, isTrue);

        Navigator.of(tester.element(find.text('Sheet form body'))).pop();
        await tester.pumpAndSettle();
        expect(find.text('Sheet form body'), findsNothing);
      },
    );
  });
}
