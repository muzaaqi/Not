import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/active_tasks_screen.dart';
import 'package:not_mobile/features/tasks/ui/task_card.dart';

class _ActiveCallLog {
  final List<({String taskId, TaskStatus? status})> updates = [];
  Future<void> Function(String taskId, TaskStatus? status)? onUpdate;
}

class _FakeTasksController extends TasksController {
  _FakeTasksController(this._log);

  final _ActiveCallLog _log;

  @override
  FutureOr<void> build() {}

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
    final handler = _log.onUpdate;
    if (handler != null) {
      await handler(taskId, status);
    }
  }
}

ActiveTask _activeTask({
  required String id,
  required String projectId,
  required String projectName,
  String? projectIcon,
  required String title,
  String description = '',
  String createdBy = 'human',
  String? createdByLabel,
}) {
  final now = DateTime.utc(2026, 12, 26, 9, 0);
  return ActiveTask(
    task: Task(
      id: id,
      projectId: projectId,
      title: title,
      status: TaskStatus.doing,
      description: description,
      position: 1024,
      createdBy: createdBy,
      createdByLabel: createdByLabel,
      version: 1,
      createdAt: now,
      updatedAt: now,
    ),
    projectName: projectName,
    projectIcon: projectIcon,
  );
}

Widget _wrapScreen({
  required _ActiveCallLog log,
  required Stream<List<ActiveTask>> Function() activeStream,
  Map<String, ({int total, int done})> subtaskCounts = const {},
  Map<String, int> linkCounts = const {},
  ThemeData? theme,
  double textScale = 1.0,
}) {
  final container = ProviderContainer(
    overrides: [
      tasksControllerProvider.overrideWith(() => _FakeTasksController(log)),
      activeTasksProvider.overrideWith((ref) => activeStream()),
      allSubtaskCountsProvider.overrideWith(
        (ref) => Stream.value(subtaskCounts),
      ),
      allTaskLinkCountsProvider.overrideWith((ref) => Stream.value(linkCounts)),
    ],
  );
  addTearDown(container.dispose);

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: theme ?? NotTheme.light(),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: const Scaffold(body: ActiveTasksScreen()),
    ),
  );
}

void main() {
  testWidgets(
    'renders loading indicator, error state with retry, and empty state with Add task CTA',
    (tester) async {
      final log = _ActiveCallLog();
      final loadingController = StreamController<List<ActiveTask>>();
      addTearDown(loadingController.close);

      await tester.pumpWidget(
        _wrapScreen(log: log, activeStream: () => loadingController.stream),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        _wrapScreen(
          log: log,
          activeStream: () =>
              Stream<List<ActiveTask>>.error(StateError('boom')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorLoadTasks), findsOneWidget);
      expect(find.text(AppStrings.retry), findsOneWidget);

      await tester.pumpWidget(
        _wrapScreen(log: log, activeStream: () => Stream.value(const [])),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyActiveTitle), findsOneWidget);
      expect(find.text(AppStrings.emptyActiveBody), findsOneWidget);
      expect(find.text(AppStrings.addTask), findsOneWidget);
    },
  );

  testWidgets(
    'groups doing tasks by project and displays subtask and link chips on TaskCard',
    (tester) async {
      final log = _ActiveCallLog();
      final items = [
        _activeTask(
          id: 't1',
          projectId: 'p1',
          projectName: 'Thesis',
          title: 'Write literature review',
          description: 'Summarize core papers',
        ),
        _activeTask(
          id: 't2',
          projectId: 'p2',
          projectName: 'Mobile App',
          title: 'Ship active view',
          createdBy: 'agent',
          createdByLabel: 'Codex',
        ),
        _activeTask(
          id: 't3',
          projectId: 'p1',
          projectName: 'Thesis',
          title: 'Check citations',
        ),
      ];

      await tester.pumpWidget(
        _wrapScreen(
          log: log,
          activeStream: () => Stream.value(items),
          subtaskCounts: const {'t1': (total: 3, done: 1)},
          linkCounts: const {'t1': 2},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thesis'), findsOneWidget);
      expect(find.text('Mobile App'), findsOneWidget);
      expect(find.byType(TaskCard), findsNWidgets(3));
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('2 notes'), findsOneWidget);
      expect(find.text('Codex'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    },
  );

  testWidgets(
    'filters active tasks by search query and All, Human, Agent chips and clears filters',
    (tester) async {
      final log = _ActiveCallLog();
      final items = [
        _activeTask(
          id: 't1',
          projectId: 'p1',
          projectName: 'Thesis',
          title: 'Draft methodology',
          description: 'Qualitative interviews',
          createdBy: 'human',
        ),
        _activeTask(
          id: 't2',
          projectId: 'p2',
          projectName: 'API Service',
          title: 'Audit OpenAPI spec',
          createdBy: 'agent',
          createdByLabel: 'Claude',
        ),
      ];

      await tester.pumpWidget(
        _wrapScreen(log: log, activeStream: () => Stream.value(items)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.filterAgent));
      await tester.pumpAndSettle();
      expect(find.text('Audit OpenAPI spec'), findsOneWidget);
      expect(find.text('Draft methodology'), findsNothing);

      await tester.tap(find.text(AppStrings.filterHuman));
      await tester.pumpAndSettle();
      expect(find.text('Draft methodology'), findsOneWidget);
      expect(find.text('Audit OpenAPI spec'), findsNothing);

      await tester.enterText(find.byType(TextField), 'API Service');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noMatchingTasksTitle), findsOneWidget);
      expect(find.text(AppStrings.clearFilters), findsOneWidget);

      await tester.tap(find.text(AppStrings.clearFilters));
      await tester.pumpAndSettle();
      expect(find.text('Draft methodology'), findsOneWidget);
      expect(find.text('Audit OpenAPI spec'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Qualitative interviews');
      await tester.pumpAndSettle();
      expect(find.text('Draft methodology'), findsOneWidget);
      expect(find.text('Audit OpenAPI spec'), findsNothing);

      await tester.enterText(find.byType(TextField), 'API Service');
      await tester.pumpAndSettle();
      expect(find.text('Audit OpenAPI spec'), findsOneWidget);
      expect(find.text('Draft methodology'), findsNothing);
    },
  );

  testWidgets(
    'advances and regresses task status with Undo toast restoring Doing',
    (tester) async {
      final log = _ActiveCallLog();
      final items = [
        _activeTask(
          id: 't1',
          projectId: 'p1',
          projectName: 'Mobile App',
          title: 'Build Active view',
        ),
      ];

      await tester.pumpWidget(
        _wrapScreen(log: log, activeStream: () => Stream.value(items)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.advanceStatus));
      await tester.pumpAndSettle();

      expect(log.updates.last, (taskId: 't1', status: TaskStatus.done));
      expect(
        find.text('${AppStrings.movedToStatus} ${AppStrings.statusDone}'),
        findsOneWidget,
      );

      await tester.tap(find.text(AppStrings.undo));
      await tester.pumpAndSettle();
      expect(log.updates.last, (taskId: 't1', status: TaskStatus.doing));

      await tester.tap(find.bySemanticsLabel(AppStrings.moveBackStatus));
      await tester.pumpAndSettle();
      expect(log.updates.last, (taskId: 't1', status: TaskStatus.todo));
      expect(
        find.text('${AppStrings.movedToStatus} ${AppStrings.statusTodo}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'guards duplicate taps and restores task via Undo after card leaves Active',
    (tester) async {
      final streamController = StreamController<List<ActiveTask>>.broadcast();
      addTearDown(streamController.close);
      final pendingMove = Completer<void>();
      final item = _activeTask(
        id: 't1',
        projectId: 'p1',
        projectName: 'Mobile App',
        title: 'Build Active view',
      );
      final log = _ActiveCallLog()
        ..onUpdate = (taskId, status) async {
          if (status == TaskStatus.done) {
            await pendingMove.future;
            streamController.add(const []);
          } else if (status == TaskStatus.doing) {
            streamController.add([item]);
          }
        };

      await tester.pumpWidget(
        _wrapScreen(log: log, activeStream: () => streamController.stream),
      );
      streamController.add([item]);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(AppStrings.advanceStatus));
      await tester.tap(find.bySemanticsLabel(AppStrings.advanceStatus));
      await tester.pump();
      expect(log.updates, hasLength(1));

      pendingMove.complete();
      await tester.pumpAndSettle();
      expect(find.text('Build Active view'), findsNothing);
      expect(
        find.text('${AppStrings.movedToStatus} ${AppStrings.statusDone}'),
        findsOneWidget,
      );

      await tester.tap(find.text(AppStrings.undo));
      await tester.pumpAndSettle();
      expect(log.updates.last, (taskId: 't1', status: TaskStatus.doing));
      expect(find.text('Build Active view'), findsOneWidget);
    },
  );

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final log = _ActiveCallLog();
      final items = [
        _activeTask(
          id: 't1',
          projectId: 'p1',
          projectName:
              'Very Long Project Name That Wraps Cleanly On Narrow Phones',
          title:
              'Implement cross-project active tasks view with clean grouping',
          description:
              'Ensure zero overflow with narrow screen and large text scale.',
          createdBy: 'agent',
          createdByLabel: 'Assistant',
        ),
      ];

      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        await tester.pumpWidget(
          _wrapScreen(
            log: log,
            activeStream: () => Stream.value(items),
            subtaskCounts: const {'t1': (total: 4, done: 2)},
            linkCounts: const {'t1': 3},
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
