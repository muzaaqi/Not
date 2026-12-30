import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_button.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/add_task_sheet.dart';

class _AddTaskLog {
  final List<
    ({
      String projectId,
      String title,
      String description,
      TaskStatus status,
      String? parentId,
    })
  >
  creates = [];
}

class _FakeTasksController extends TasksController {
  _FakeTasksController(this._log);

  final _AddTaskLog _log;
  int _counter = 0;

  @override
  FutureOr<void> build() {}

  @override
  Future<Task> createTask({
    required String projectId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    NotCardColor? color,
    String? parentId,
  }) async {
    _counter += 1;
    _log.creates.add((
      projectId: projectId,
      title: title,
      description: description,
      status: status,
      parentId: parentId,
    ));
    final now = DateTime.utc(2026, 12, 26, 9, 0);
    return Task(
      id: 'task_$_counter',
      projectId: projectId,
      parentId: parentId,
      title: title,
      status: status,
      description: description,
      position: _counter * 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }
}

Widget _host(
  WidgetTester tester, {
  required _AddTaskLog log,
  TaskStatus initialStatus = TaskStatus.todo,
}) {
  final container = ProviderContainer(
    overrides: [
      tasksControllerProvider.overrideWith(() => _FakeTasksController(log)),
    ],
  );
  addTearDown(container.dispose);

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: NotTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAddTaskSheet(
              context,
              projectId: 'proj_1',
              initialStatus: initialStatus,
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'creates task with description, status, and queued subtasks without asking project',
    (tester) async {
      final log = _AddTaskLog();
      await tester.pumpWidget(
        _host(tester, log: log, initialStatus: TaskStatus.doing),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.projectLabel), findsNothing);
      expect(find.text(AppStrings.linkedNotesLabel), findsOneWidget);
      expect(find.text(AppStrings.linkedNotesPlaceholder), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Ship mobile board');
      await tester.enterText(fields.at(1), 'Include drag reorder');
      await tester.enterText(fields.at(2), 'Write widget tests');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel(AppStrings.addSubtask));
      await tester.pump();

      expect(find.text('Write widget tests'), findsOneWidget);

      final submitButton = find.widgetWithText(NotButton, AppStrings.addTask);
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(log.creates.length, 2);
      expect(log.creates[0], (
        projectId: 'proj_1',
        title: 'Ship mobile board',
        description: 'Include drag reorder',
        status: TaskStatus.doing,
        parentId: null,
      ));
      expect(log.creates[1], (
        projectId: 'proj_1',
        title: 'Write widget tests',
        description: '',
        status: TaskStatus.todo,
        parentId: 'task_1',
      ));
      expect(find.text(AppStrings.taskCreated), findsOneWidget);
    },
  );

  testWidgets('preserves draft when dismissed and clears draft on Cancel', (
    tester,
  ) async {
    final log = _AddTaskLog();
    await tester.pumpWidget(_host(tester, log: log));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Half finished');
    await tester.pump();

    Navigator.of(tester.element(find.text(AppStrings.taskTitleLabel))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.draftRestoredLabel), findsOneWidget);
    expect(find.text('Half finished'), findsOneWidget);

    final cancelButton = find.text(AppStrings.cancel);
    await tester.ensureVisible(cancelButton);
    await tester.tap(cancelButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.draftRestoredLabel), findsNothing);
    expect(find.text('Half finished'), findsNothing);
  });
}
