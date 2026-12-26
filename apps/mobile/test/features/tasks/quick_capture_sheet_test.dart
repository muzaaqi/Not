import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_button.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/quick_capture_sheet.dart';

class _FakeTasksController extends TasksController {
  String? lastProjectId;
  String? lastTitle;

  @override
  FutureOr<void> build() {}

  @override
  Future<Task> createTask({
    required String projectId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    String? parentId,
  }) async {
    lastProjectId = projectId;
    lastTitle = title;
    final now = DateTime.utc(2026, 12, 26, 7, 0);
    return Task(
      id: 'task_new',
      projectId: projectId,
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
}

Project _project({
  required String id,
  required String name,
  bool isInbox = false,
}) {
  final now = DateTime.utc(2026, 12, 26, 7, 0);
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

void main() {
  testWidgets(
    'defaults to General, shows explicit labels, and validates empty title',
    (tester) async {
      final controller = _FakeTasksController();
      final projects = [
        _project(id: 'proj_general', name: 'General', isInbox: true),
        _project(id: 'proj_thesis', name: 'Thesis'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectsStreamProvider(
              includeArchived: false,
            ).overrideWith((ref) => Stream.value(projects)),
            tasksControllerProvider.overrideWith(() => controller),
          ],
          child: MaterialApp(
            theme: NotTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showQuickCaptureSheet(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.quickCapture), findsOneWidget);
      expect(find.text(AppStrings.taskTitleLabel), findsOneWidget);
      expect(find.text(AppStrings.projectLabel), findsOneWidget);
      expect(find.text(AppStrings.quickCaptureProjectHelper), findsOneWidget);

      await tester.tap(find.text(AppStrings.addTask));
      await tester.pump();

      expect(find.text(AppStrings.taskTitleRequired), findsOneWidget);
      expect(controller.lastTitle, isNull);
    },
  );

  testWidgets('creates a task in the selected project and closes the sheet', (
    tester,
  ) async {
    final controller = _FakeTasksController();
    final projects = [
      _project(id: 'proj_general', name: 'General', isInbox: true),
      _project(id: 'proj_thesis', name: 'Thesis'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectsStreamProvider(
            includeArchived: false,
          ).overrideWith((ref) => Stream.value(projects)),
          tasksControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showQuickCaptureSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Review literature');
    await tester.tap(find.text('Thesis'));
    await tester.pump();
    await tester.tap(find.text(AppStrings.addTask));
    await tester.pumpAndSettle();

    expect(controller.lastProjectId, 'proj_thesis');
    expect(controller.lastTitle, 'Review literature');
    expect(find.text(AppStrings.quickCapture), findsNothing);
    expect(find.text(AppStrings.taskCreated), findsOneWidget);
  });

  testWidgets('disables submit when no active projects are available yet', (
    tester,
  ) async {
    final controller = _FakeTasksController();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectsStreamProvider(
            includeArchived: false,
          ).overrideWith((ref) => Stream.value(const <Project>[])),
          tasksControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showQuickCaptureSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final addButton = tester.widget<NotButton>(
      find.widgetWithText(NotButton, AppStrings.addTask),
    );
    expect(addButton.onPressed, isNull);
  });
}
