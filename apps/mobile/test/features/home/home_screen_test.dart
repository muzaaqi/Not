import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/home/providers/home_search_providers.dart';
import 'package:not_mobile/features/home/ui/home_screen.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/search/data/search_repository.dart';
import 'package:not_mobile/features/settings/data/agent_activity_model.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';

class _MockSearchRepository extends Mock implements SearchRepository {}

void main() {
  final sampleProject = Project(
    id: 'proj-1',
    name: 'Not App',
    isInbox: false,
    createdBy: 'human',
    version: 1,
    createdAt: DateTime.utc(2026, 12, 29, 1),
    updatedAt: DateTime.utc(2026, 12, 29, 1),
  );

  final sampleActiveTask = ActiveTask(
    task: Task(
      id: 'task-1',
      projectId: 'proj-1',
      title: 'Build Home Hub',
      status: TaskStatus.doing,
      description: 'Combine search and summary',
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: DateTime.utc(2026, 12, 29, 2),
      updatedAt: DateTime.utc(2026, 12, 29, 2),
    ),
    projectName: 'Not App',
  );

  final sampleNote = NoteSummary(
    id: 'note-1',
    projectId: 'proj-1',
    title: 'Design notes',
    bodyPreview: 'Home hub layout decisions',
    createdBy: 'human',
    version: 1,
    createdAt: DateTime.utc(2026, 12, 29, 3),
    updatedAt: DateTime.utc(2026, 12, 29, 3),
  );

  final sampleActivity = AgentActivityItem(
    id: 'act-1',
    projectId: 'proj-1',
    entityType: AgentActivityEntityType.task,
    entityId: 'task-1',
    action: AgentActivityAction.createTask,
    createdAt: DateTime.utc(2026, 12, 29, 4),
  );

  Widget wrap({
    required SearchRepository searchRepository,
    List<AgentActivityItem> activities = const [],
    bool failActivity = false,
    ThemeData? theme,
    double textScale = 1.0,
  }) {
    final container = ProviderContainer(
      overrides: [
        searchRepositoryProvider.overrideWithValue(searchRepository),
        projectsStreamProvider(includeArchived: false)
            .overrideWith((ref) => Stream.value([sampleProject])),
        activeTasksProvider.overrideWith(
          (ref) => Stream.value([sampleActiveTask]),
        ),
        recentNotesProvider(includeArchivedProjects: false)
            .overrideWith((ref) => Stream.value([sampleNote])),
        agentActivityProvider.overrideWith((ref) async {
          if (failActivity) {
            throw Exception('offline');
          }
          return activities;
        }),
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
          child: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
  }

  testWidgets(
    'renders stats strip, in-progress task, recent note, and activity',
    (tester) async {
      final searchRepository = _MockSearchRepository();
      await tester.pumpWidget(
        wrap(searchRepository: searchRepository, activities: [sampleActivity]),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.navHome), findsOneWidget);
      expect(find.text('Build Home Hub'), findsOneWidget);
      expect(find.text('Design notes'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.homeRecentAgentActivityTitle),
        findsOneWidget,
      );
    },
  );

  testWidgets('hides agent activity cleanly when empty or errored', (
    tester,
  ) async {
    final searchRepository = _MockSearchRepository();
    await tester.pumpWidget(
      wrap(searchRepository: searchRepository, failActivity: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('Build Home Hub'), findsOneWidget);
    expect(find.text(AppStrings.homeRecentAgentActivityTitle), findsNothing);
  });

  testWidgets(
    'switches to global search results with filter chips and returns when cleared',
    (tester) async {
      final searchRepository = _MockSearchRepository();
      when(() => searchRepository.search(query: 'hub', type: 'all')).thenAnswer(
        (_) async => [
          SearchResultItem(
            entityType: SearchEntityType.task,
            id: 'task-1',
            projectId: 'proj-1',
            projectName: 'Not App',
            title: 'Matched Task',
            preview: 'desc',
            updatedAt: DateTime.utc(2026, 12, 29, 5),
          ),
        ],
      );
      when(() => searchRepository.search(query: 'hub', type: 'notes'))
          .thenAnswer((_) async => const []);

      await tester.pumpWidget(wrap(searchRepository: searchRepository));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'hub');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Matched Task'), findsOneWidget);
      await tester.tap(find.text(AppStrings.searchFilterNotes));
      await tester.pumpAndSettle();

      verify(() => searchRepository.search(query: 'hub', type: 'notes'))
          .called(1);
      expect(find.text(AppStrings.noSearchResultsTitle), findsOneWidget);
    },
  );

  testWidgets('includes matching local projects in global search results', (
    tester,
  ) async {
    final searchRepository = _MockSearchRepository();
    when(() => searchRepository.search(query: 'not app', type: 'all'))
        .thenAnswer((_) async => const []);

    await tester.pumpWidget(wrap(searchRepository: searchRepository));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'not app');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Not App'), findsWidgets);
    expect(find.text(AppStrings.projectLabel), findsOneWidget);
  });

  testWidgets(
    'renders cleanly at 360x800 with 1.3x text scale in light and dark',
    (tester) async {
      final searchRepository = _MockSearchRepository();
      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        await tester.pumpWidget(
          wrap(
            searchRepository: searchRepository,
            activities: [sampleActivity],
            theme: theme,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Build Home Hub'), findsOneWidget);
        expect(find.text('Design notes'), findsOneWidget);
      }
    },
  );
}
