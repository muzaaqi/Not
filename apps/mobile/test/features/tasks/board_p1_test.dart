import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';
import 'package:not_mobile/features/tasks/ui/project_board_screen.dart';

void main() {
  final now = DateTime.utc(2026, 12, 29);
  final project = Project(
    id: 'p-1',
    name: 'Not App',
    isInbox: false,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
  final todoTask = Task(
    id: 't-1',
    projectId: 'p-1',
    title: 'First todo',
    status: TaskStatus.todo,
    description: '',
    position: 1024,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
  final doneTask = Task(
    id: 't-2',
    projectId: 'p-1',
    title: 'Finished task',
    status: TaskStatus.done,
    description: '',
    position: 1024,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );

  Widget wrap({Project? overrideProject}) {
    final container = ProviderContainer(
      overrides: [
        projectsStreamProvider(includeArchived: true)
            .overrideWith((ref) => Stream.value([overrideProject ?? project])),
        projectTasksProvider('p-1')
            .overrideWith((ref) => Stream.value([todoTask, doneTask])),
        projectTaskLinkCountsProvider('p-1')
            .overrideWith((ref) => Stream.value(const <String, int>{})),
      ],
    );
    addTearDown(container.dispose);
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: NotTheme.light(),
        home: const ProjectBoardScreen(projectId: 'p-1'),
      ),
    );
  }

  testWidgets('enters multi-select mode and shows bulk controls', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(AppStrings.selectTasks));
    await tester.pumpAndSettle();

    expect(find.text('1 ${AppStrings.selectedSuffix}'), findsOneWidget);
    expect(find.text(AppStrings.selectAll), findsOneWidget);
    expect(find.text(AppStrings.delete), findsOneWidget);
  });

  testWidgets('collapses and expands Done column', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('${AppStrings.statusDone} (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Finished task'), findsOneWidget);
    expect(find.text(AppStrings.archiveAllDone), findsOneWidget);

    await tester.tap(find.text(AppStrings.collapseDone));
    await tester.pumpAndSettle();

    expect(find.text('Finished task'), findsNothing);
    expect(find.text(AppStrings.expandDone), findsWidgets);
  });

  testWidgets('hides selection and archive-all-done on archived project', (
    tester,
  ) async {
    final archived = project.copyWith(archivedAt: now);
    await tester.pumpWidget(wrap(overrideProject: archived));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(AppStrings.selectTasks), findsNothing);
    await tester.tap(find.text('${AppStrings.statusDone} (1)'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.archiveAllDone), findsNothing);
  });
}
