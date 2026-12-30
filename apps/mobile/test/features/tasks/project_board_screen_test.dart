import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/project_board_screen.dart';
import 'package:not_mobile/features/tasks/ui/task_card.dart';

class _BoardCallLog {
  final List<String> advancedIds = [];
  final List<({String taskId, TaskStatus? status})> updates = [];
}

class _FakeTasksController extends TasksController {
  _FakeTasksController(this._log);

  final _BoardCallLog _log;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> advanceStatus(String taskId) async {
    _log.advancedIds.add(taskId);
  }

  @override
  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    TaskStatus? status,
    NotCardColor? color,
    bool clearColor = false,
    int? position,
  }) async {
    _log.updates.add((taskId: taskId, status: status));
  }
}

Project _project({
  String id = 'proj_1',
  String name = 'Mobile App',
  DateTime? archivedAt,
}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Project(
    id: id,
    name: name,
    isInbox: false,
    archivedAt: archivedAt,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Task _task({
  required String id,
  String? parentId,
  required String title,
  TaskStatus status = TaskStatus.todo,
  String createdBy = 'human',
  String? createdByLabel,
}) {
  final now = DateTime.utc(2026, 12, 26, 8, 0);
  return Task(
    id: id,
    projectId: 'proj_1',
    parentId: parentId,
    title: title,
    status: status,
    description: '',
    position: 1024,
    createdBy: createdBy,
    createdByLabel: createdByLabel,
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrapBoard({
  required _BoardCallLog log,
  required List<Project> projects,
  required List<Task> tasks,
  Map<String, int> linkCounts = const {},
  List<NoteSummary> notes = const [],
  ThemeData? theme,
  double textScale = 1.0,
}) {
  final container = ProviderContainer(
    overrides: [
      tasksControllerProvider.overrideWith(() => _FakeTasksController(log)),
      projectsStreamProvider(includeArchived: true)
          .overrideWith((ref) => Stream.value(projects)),
      projectNotesProvider('proj_1').overrideWith((ref) => Stream.value(notes)),
      allNoteLinkCountsProvider.overrideWith(
        (ref) => Stream.value(const <String, int>{}),
      ),
      projectTasksProvider('proj_1').overrideWith((ref) => Stream.value(tasks)),
      projectTaskLinkCountsProvider('proj_1')
          .overrideWith((ref) => Stream.value(linkCounts)),
    ],
  );
  addTearDown(container.dispose);

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: theme ?? NotTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: const ProjectBoardScreen(projectId: 'proj_1'),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'shows status bar counts (Todo, Doing, Done) and switches one column at a time',
    (tester) async {
      final log = _BoardCallLog();
      final tasks = [
        _task(id: 't1', title: 'Todo task', status: TaskStatus.todo),
        _task(id: 't2', title: 'Doing task', status: TaskStatus.doing),
        _task(id: 't3', title: 'Done task', status: TaskStatus.done),
      ];

      await tester.pumpWidget(
        _wrapBoard(log: log, projects: [_project()], tasks: tasks),
      );
      await tester.pumpAndSettle();

      expect(find.text('${AppStrings.statusTodo} (1)'), findsOneWidget);
      expect(find.text('${AppStrings.statusDoing} (1)'), findsOneWidget);
      expect(find.text('${AppStrings.statusDone} (1)'), findsOneWidget);
      expect(find.text('Todo task'), findsOneWidget);
      expect(find.text('Doing task'), findsNothing);
      expect(find.text('Done task'), findsNothing);

      await tester.tap(find.text('${AppStrings.statusDoing} (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Doing task'), findsOneWidget);
      expect(find.text('Todo task'), findsNothing);

      await tester.tap(find.text('${AppStrings.statusDone} (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Done task'), findsOneWidget);
    },
  );

  testWidgets(
    'advances task with arrow button and Undo toast restores previous status',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final log = _BoardCallLog();
        final tasks = [
          _task(id: 't1', title: 'Todo task', status: TaskStatus.todo),
        ];

        await tester.pumpWidget(
          _wrapBoard(log: log, projects: [_project()], tasks: tasks),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel(AppStrings.advanceStatus));
        await tester.pumpAndSettle();

        expect(log.updates.first, (taskId: 't1', status: TaskStatus.doing));
        expect(
          find.text('${AppStrings.movedToStatus} ${AppStrings.statusDoing}'),
          findsOneWidget,
        );

        await tester.tap(find.text(AppStrings.undo));
        await tester.pumpAndSettle();

        expect(log.updates, [
          (taskId: 't1', status: TaskStatus.doing),
          (taskId: 't1', status: TaskStatus.todo),
        ]);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'excludes subtasks from top-level list and displays subtask progress on parent card',
    (tester) async {
      final log = _BoardCallLog();
      final tasks = [
        _task(id: 't1', title: 'Parent task', status: TaskStatus.todo),
        _task(
          id: 's1',
          parentId: 't1',
          title: 'Child done',
          status: TaskStatus.done,
        ),
        _task(
          id: 's2',
          parentId: 't1',
          title: 'Child todo',
          status: TaskStatus.todo,
        ),
      ];

      await tester.pumpWidget(
        _wrapBoard(
          log: log,
          projects: [_project()],
          tasks: tasks,
          linkCounts: const {'t1': 2},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TaskCard), findsOneWidget);
      expect(find.text('Parent task'), findsOneWidget);
      expect(find.text('Child todo'), findsNothing);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('2 ${AppStrings.notesCountPlural}'), findsOneWidget);
    },
  );

  testWidgets(
    'shows read-only banner and hides advance controls for archived projects',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final log = _BoardCallLog();
        final archivedProject = _project(
          archivedAt: DateTime.utc(2026, 12, 26, 8, 0),
        );
        final tasks = [
          _task(id: 't1', title: 'Archived task', status: TaskStatus.todo),
        ];

        await tester.pumpWidget(
          _wrapBoard(log: log, projects: [archivedProject], tasks: tasks),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(AppStrings.projectArchivedReadOnlyError),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(AppStrings.advanceStatus), findsNothing);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale',
    (tester) async {
      final log = _BoardCallLog();
      final tasks = [
        _task(
          id: 't1',
          title: 'Long coursework board task title for narrow viewport check',
          status: TaskStatus.todo,
          createdBy: 'agent',
          createdByLabel: 'agent-worker',
        ),
      ];

      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapBoard(
            log: log,
            projects: [_project()],
            tasks: tasks,
            linkCounts: const {'t1': 1},
            theme: theme,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('shows drag handles when column has multiple tasks', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final log = _BoardCallLog();
      final tasks = [
        _task(id: 't1', title: 'First task', status: TaskStatus.todo),
        _task(id: 't2', title: 'Second task', status: TaskStatus.todo),
      ];

      await tester.pumpWidget(
        _wrapBoard(log: log, projects: [_project()], tasks: tasks),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(AppStrings.reorderTaskLabel),
        findsNWidgets(2),
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'switches to Notes tab and renders project notes with search and empty state',
    (tester) async {
      final log = _BoardCallLog();
      final now = DateTime.utc(2026, 12, 26, 10, 0);
      final note = NoteSummary(
        id: 'n1',
        projectId: 'proj_1',
        title: 'Sprint Plan',
        bodyPreview: 'Milestone checklist',
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        _wrapBoard(
          log: log,
          projects: [_project()],
          tasks: const [],
          notes: [note],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.tabNotes));
      await tester.pumpAndSettle();
      expect(find.text('Sprint Plan'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Missing');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noMatchingNotesTitle), findsOneWidget);
    },
  );
}
