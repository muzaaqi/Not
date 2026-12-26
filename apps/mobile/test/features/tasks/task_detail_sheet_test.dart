import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_progress_bar.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/task_detail_sheet.dart';

class _DetailCallLog {
  final List<
    ({String taskId, String? title, String? description, TaskStatus? status})
  >
  updates = [];
  final List<({String projectId, String title, String? parentId})> creates = [];
  String? deletedTaskId;
}

class _FakeTasksController extends TasksController {
  _FakeTasksController(this._log);

  final _DetailCallLog _log;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    TaskStatus? status,
    int? position,
  }) async {
    _log.updates.add((
      taskId: taskId,
      title: title,
      description: description,
      status: status,
    ));
  }

  @override
  Future<Task> createTask({
    required String projectId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    String? parentId,
  }) async {
    _log.creates.add((projectId: projectId, title: title, parentId: parentId));
    final now = DateTime.utc(2026, 12, 26, 8, 0);
    return Task(
      id: 'sub_new',
      projectId: projectId,
      parentId: parentId,
      title: title,
      status: status,
      description: description,
      position: 2048,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _log.deletedTaskId = taskId;
  }
}

Task _task({
  required String id,
  String? parentId,
  required String title,
  TaskStatus status = TaskStatus.todo,
  String description = '',
}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Task(
    id: id,
    projectId: 'proj_1',
    parentId: parentId,
    title: title,
    status: status,
    description: description,
    position: 1024,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _host(
  WidgetTester tester, {
  required _DetailCallLog log,
  required List<Task> tasks,
  bool isReadOnly = false,
}) {
  final container = ProviderContainer(
    overrides: [
      tasksControllerProvider.overrideWith(() => _FakeTasksController(log)),
      projectsStreamProvider(includeArchived: true).overrideWith(
        (ref) => Stream.value([
          Project(
            id: 'proj_1',
            name: 'Project 1',
            isInbox: false,
            archivedAt: isReadOnly ? DateTime.utc(2026, 12, 26, 8, 0) : null,
            createdBy: 'human',
            version: 1,
            createdAt: DateTime.utc(2026, 12, 26, 8, 0),
            updatedAt: DateTime.utc(2026, 12, 26, 8, 0),
          ),
        ]),
      ),
      projectTasksProvider('proj_1').overrideWith((ref) => Stream.value(tasks)),
      taskLinksProvider('t1')
          .overrideWith((ref) => Stream.value(const <TaskNoteLink>[])),
      projectNotesProvider('proj_1')
          .overrideWith((ref) => Stream.value(const <NoteSummary>[])),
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
            onPressed: () => showTaskDetailSheet(
              context,
              projectId: 'proj_1',
              taskId: 't1',
              isReadOnly: isReadOnly,
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('changes status and auto-saves updated title and description', (
    tester,
  ) async {
    final log = _DetailCallLog();
    final tasks = [
      _task(id: 't1', title: 'Draft spec', description: 'Old desc'),
    ];

    await tester.pumpWidget(_host(tester, log: log, tasks: tasks));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.save), findsNothing);

    await tester.tap(find.text(AppStrings.statusDoing));
    await tester.pump();
    expect(log.updates.first.status, TaskStatus.doing);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Updated spec');
    await tester.enterText(fields.at(1), 'New details');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(
      log.updates.any(
        (call) =>
            call.taskId == 't1' &&
            call.title == 'Updated spec' &&
            call.description == 'New details',
      ),
      isTrue,
    );
    expect(find.text(AppStrings.savedLabel), findsOneWidget);
  });

  testWidgets(
    'renders subtask checklist with progress bar, toggles subtask, and adds new subtask',
    (tester) async {
      final log = _DetailCallLog();
      final tasks = [
        _task(id: 't1', title: 'Parent task'),
        _task(
          id: 's1',
          parentId: 't1',
          title: 'First subtask',
          status: TaskStatus.done,
        ),
        _task(
          id: 's2',
          parentId: 't1',
          title: 'Second subtask',
          status: TaskStatus.todo,
        ),
      ];

      await tester.pumpWidget(_host(tester, log: log, tasks: tasks));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(NotProgressBar), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('First subtask'), findsOneWidget);
      expect(find.text('Second subtask'), findsOneWidget);
      expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pump();
      expect(
        log.updates.any(
          (call) => call.taskId == 's2' && call.status == TaskStatus.done,
        ),
        isTrue,
      );

      final fields = find.byType(TextField);
      await tester.enterText(fields.last, 'Third subtask');
      await tester.pump();
      final addSubtaskButton = find.bySemanticsLabel(AppStrings.addSubtask);
      await tester.ensureVisible(addSubtaskButton);
      await tester.tap(addSubtaskButton);
      await tester.pump();

      expect(log.creates, [
        (projectId: 'proj_1', title: 'Third subtask', parentId: 't1'),
      ]);
    },
  );

  testWidgets(
    'renders linked notes placeholder and disables editing when read-only',
    (tester) async {
      final log = _DetailCallLog();
      final tasks = [_task(id: 't1', title: 'Archived task')];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskLinksProvider('t1')
                .overrideWith((ref) => Stream.value(const <TaskNoteLink>[])),
            projectNotesProvider('proj_1')
                .overrideWith((ref) => Stream.value(const <NoteSummary>[])),
          ],
          child: _host(tester, log: log, tasks: tasks, isReadOnly: true),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.linkedNotesLabel), findsOneWidget);
      expect(find.text(AppStrings.noLinkedNotes), findsOneWidget);
      expect(find.text(AppStrings.linkNote), findsNothing);
      expect(find.text(AppStrings.createLinkedNote), findsNothing);
      expect(find.text(AppStrings.save), findsNothing);
      expect(find.bySemanticsLabel(AppStrings.addSubtask), findsNothing);

      await tester.tap(find.text(AppStrings.statusDoing));
      await tester.pump();
      expect(log.updates, isEmpty);
    },
  );

  testWidgets('hides subtask section when opened for a subtask', (
    tester,
  ) async {
    final log = _DetailCallLog();
    final tasks = [
      _task(id: 'parent', title: 'Parent'),
      _task(id: 't1', parentId: 'parent', title: 'Child subtask'),
    ];

    await tester.pumpWidget(_host(tester, log: log, tasks: tasks));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.subtasksLabel), findsNothing);
    expect(find.bySemanticsLabel(AppStrings.addSubtask), findsNothing);
  });
}
