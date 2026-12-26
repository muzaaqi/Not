import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/ui/task_card.dart';

Task _task({
  String id = 'task_1',
  String title = 'Write architecture doc',
  String description = '',
  TaskStatus status = TaskStatus.todo,
  String createdBy = 'human',
  String? createdByLabel,
}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Task(
    id: id,
    projectId: 'proj_1',
    title: title,
    status: status,
    description: description,
    position: 1024,
    createdBy: createdBy,
    createdByLabel: createdByLabel,
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrap(Widget child, {ThemeData? theme, double textScale = 1.0}) {
  return MaterialApp(
    theme: theme ?? NotTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(360, 800),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(NotSpacing.lg),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'renders title, subtask progress badge, linked note badge, agent badge, and advance button',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          TaskCard(
            task: _task(createdBy: 'agent', createdByLabel: 'claude-code'),
            totalSubtasks: 4,
            doneSubtasks: 2,
            linkedNotesCount: 3,
            onTap: () {},
            onLongPress: () {},
            onAdvance: () {},
          ),
        ),
      );

      expect(find.text('Write architecture doc'), findsOneWidget);
      expect(find.text('2/4'), findsOneWidget);
      expect(find.text('3 ${AppStrings.notesCountPlural}'), findsOneWidget);
      expect(find.text('claude-code'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowRight), findsOneWidget);
    },
  );

  testWidgets('aligns title, description, and chips on the same left edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        TaskCard(
          task: _task(
            title: 'Create PRD',
            description: 'Product spec for task manager',
          ),
          dragHandle: const SizedBox(width: 32, height: 48),
          totalSubtasks: 3,
          doneSubtasks: 0,
          onTap: () {},
          onLongPress: () {},
          onAdvance: () {},
        ),
      ),
    );

    final titleLeft = tester.getTopLeft(find.text('Create PRD')).dx;
    final descLeft = tester
        .getTopLeft(find.text('Product spec for task manager'))
        .dx;
    final badgeLeft = tester.getTopLeft(find.text('0/3')).dx;

    expect(descLeft, closeTo(titleLeft, 0.5));
    expect(badgeLeft, greaterThan(titleLeft));
    expect(badgeLeft - titleLeft, lessThan(40));
  });

  testWidgets(
    'shows muted truncated description and supports swipe left/button regress',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        var regressCount = 0;
        var advanceCount = 0;

        await tester.pumpWidget(
          _wrap(
            TaskCard(
              task: _task(
                status: TaskStatus.doing,
                description:
                    'Short summary describing the deliverable clearly.',
              ),
              onTap: () {},
              onLongPress: () {},
              onAdvance: () => advanceCount++,
              onRegress: () => regressCount++,
            ),
          ),
        );

        final descWidget = tester.widget<Text>(
          find.text('Short summary describing the deliverable clearly.'),
        );
        expect(descWidget.maxLines, 2);
        expect(descWidget.overflow, TextOverflow.ellipsis);

        await tester.tap(find.bySemanticsLabel(AppStrings.moveBackStatus));
        await tester.pump();
        expect(regressCount, 1);

        await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
        await tester.pumpAndSettle();
        expect(regressCount, 2);
        expect(advanceCount, 0);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'calls onAdvance when tapping the arrow button or swiping right',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        var advanceCount = 0;

        await tester.pumpWidget(
          _wrap(
            TaskCard(
              task: _task(),
              onTap: () {},
              onLongPress: () {},
              onAdvance: () => advanceCount++,
            ),
          ),
        );

        await tester.tap(find.bySemanticsLabel(AppStrings.advanceStatus));
        await tester.pump();
        expect(advanceCount, 1);

        await tester.drag(find.byType(Dismissible), const Offset(500, 0));
        await tester.pumpAndSettle();
        expect(advanceCount, 2);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'hides advance button and disables swipe on Done tasks and when read-only',
    (tester) async {
      var advanceCount = 0;

      await tester.pumpWidget(
        _wrap(
          TaskCard(
            task: _task(status: TaskStatus.done),
            onTap: () {},
            onLongPress: () {},
            onAdvance: () => advanceCount++,
          ),
        ),
      );
      expect(find.bySemanticsLabel(AppStrings.advanceStatus), findsNothing);
      expect(find.byType(Dismissible), findsNothing);

      await tester.pumpWidget(
        _wrap(
          TaskCard(
            task: _task(status: TaskStatus.todo),
            isReadOnly: true,
            onTap: () {},
            onLongPress: () {},
            onAdvance: () => advanceCount++,
          ),
        ),
      );
      expect(find.bySemanticsLabel(AppStrings.advanceStatus), findsNothing);
      expect(find.byType(Dismissible), findsNothing);
      expect(advanceCount, 0);
    },
  );

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale',
    (tester) async {
      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrap(
            TaskCard(
              task: _task(
                title: 'Implement long offline conflict handling flow for coursework board',
                createdBy: 'agent',
                createdByLabel: 'automation-agent-worker',
              ),
              totalSubtasks: 12,
              doneSubtasks: 9,
              linkedNotesCount: 1,
              onTap: () {},
              onLongPress: () {},
              onAdvance: () {},
            ),
            theme: theme,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
