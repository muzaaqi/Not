import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/task_actions_sheet.dart';

class _TaskActionLog {
  final List<({String taskId, String targetProjectId, TaskStatus? status})>
  moveCalls = [];
  String? duplicatedTaskId;
  String? deletedTaskId;
  String? advancedTaskId;
}

class _FakeTasksController extends TasksController {
  _FakeTasksController(this._log);

  final _TaskActionLog _log;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> advanceStatus(String taskId) async {
    _log.advancedTaskId = taskId;
  }

  @override
  Future<void> moveTask({
    required String taskId,
    required String targetProjectId,
    TaskStatus? status,
    int? position,
  }) async {
    _log.moveCalls.add((
      taskId: taskId,
      targetProjectId: targetProjectId,
      status: status,
    ));
  }

  @override
  Future<void> duplicateTask(String taskId) async {
    _log.duplicatedTaskId = taskId;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _log.deletedTaskId = taskId;
  }
}

Project _project(String id, String name, {bool isInbox = false}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Project(
    id: id,
    name: name,
    isInbox: isInbox,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Task _task({
  String id = 'task_1',
  String projectId = 'proj_a',
  TaskStatus status = TaskStatus.todo,
}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Task(
    id: id,
    projectId: projectId,
    title: 'Prepare demo slides',
    status: status,
    description: '',
    position: 1024,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _host(
  WidgetTester tester, {
  required _TaskActionLog log,
  required Task task,
  List<Project> projects = const [],
  bool isReadOnly = false,
  Map<String, int> linkCounts = const {},
}) {
  final container = ProviderContainer(
    overrides: [
      tasksControllerProvider.overrideWith(() => _FakeTasksController(log)),
      projectsStreamProvider(includeArchived: false)
          .overrideWith((ref) => Stream.value(projects)),
      projectsStreamProvider(includeArchived: true)
          .overrideWith((ref) => Stream.value(projects)),
      projectTaskLinkCountsProvider(task.projectId)
          .overrideWith((ref) => Stream.value(linkCounts)),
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
            onPressed: () => showTaskActionsSheet(
              context,
              task: task,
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
  testWidgets(
    'moves task to another active project and Undo toast moves it back',
    (tester) async {
      final log = _TaskActionLog();
      final task = _task(status: TaskStatus.doing);
      final projects = [
        _project('proj_a', 'Project A'),
        _project('proj_b', 'Project B'),
      ];

      await tester.pumpWidget(
        _host(tester, log: log, task: task, projects: projects),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.moveToProject));
      await tester.pumpAndSettle();

      expect(find.text('Project A'), findsNothing);
      await tester.tap(find.text('Project B'));
      await tester.pumpAndSettle();

      expect(log.moveCalls, [
        (taskId: 'task_1', targetProjectId: 'proj_b', status: null),
      ]);
      expect(find.text(AppStrings.taskMoved), findsOneWidget);

      await tester.tap(find.text(AppStrings.undo));
      await tester.pumpAndSettle();

      expect(log.moveCalls, [
        (taskId: 'task_1', targetProjectId: 'proj_b', status: null),
        (taskId: 'task_1', targetProjectId: 'proj_a', status: TaskStatus.doing),
      ]);
    },
  );

  testWidgets('duplicates task and shows confirmation SnackBar', (
    tester,
  ) async {
    final log = _TaskActionLog();
    await tester.pumpWidget(_host(tester, log: log, task: _task()));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.duplicate));
    await tester.pumpAndSettle();

    expect(log.duplicatedTaskId, 'task_1');
    expect(find.text(AppStrings.taskDuplicated), findsOneWidget);
  });

  testWidgets('confirms before deleting task', (tester) async {
    final log = _TaskActionLog();
    await tester.pumpWidget(_host(tester, log: log, task: _task()));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.deleteTaskConfirmTitle), findsOneWidget);
    expect(log.deletedTaskId, isNull);

    await tester.tap(find.text(AppStrings.delete));
    await tester.pumpAndSettle();

    expect(log.deletedTaskId, 'task_1');
    expect(find.text(AppStrings.taskDeleted), findsOneWidget);
  });

  testWidgets('hides mutating actions when project is read-only', (
    tester,
  ) async {
    final log = _TaskActionLog();
    await tester.pumpWidget(
      _host(tester, log: log, task: _task(), isReadOnly: true),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.advanceStatus), findsNothing);
    expect(find.text(AppStrings.moveToProject), findsNothing);
    expect(find.text(AppStrings.duplicate), findsNothing);
    expect(find.text(AppStrings.delete), findsNothing);
    expect(find.text(AppStrings.projectArchivedReadOnlyError), findsOneWidget);
  });

  testWidgets('warns when moving a task that has linked notes', (tester) async {
    final log = _TaskActionLog();
    final task = _task();
    final projects = [
      _project('proj_a', 'Project A'),
      _project('proj_b', 'Project B'),
    ];

    await tester.pumpWidget(
      _host(
        tester,
        log: log,
        task: task,
        projects: projects,
        linkCounts: const {'task_1': 2},
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.moveToProject));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.moveClearsLinksWarning), findsOneWidget);
  });

  testWidgets('shows noOtherProjects when only current project exists', (
    tester,
  ) async {
    final log = _TaskActionLog();
    final projects = [_project('proj_a', 'Project A')];

    await tester.pumpWidget(
      _host(tester, log: log, task: _task(), projects: projects),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.moveToProject));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.noOtherProjects), findsOneWidget);
  });
}
