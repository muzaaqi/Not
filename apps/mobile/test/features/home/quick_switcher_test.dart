import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/home/data/recent_items_store.dart';
import 'package:not_mobile/features/home/ui/quick_switcher_sheet.dart';
import 'package:not_mobile/features/notes/data/note_model.dart';
import 'package:not_mobile/features/notes/providers/notes_providers.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';
import 'package:not_mobile/features/tasks/providers/tasks_providers.dart';

class _MockRecentItemsStore extends Mock implements RecentItemsStore {}

void main() {
  final now = DateTime.utc(2026, 12, 29);

  testWidgets('shows recently opened items and filters live by query', (
    tester,
  ) async {
    final store = _MockRecentItemsStore();
    when(store.load).thenAnswer(
      (_) async => [
        RecentItem(
          type: RecentEntityType.project,
          id: 'p-1',
          title: 'Recent Alpha',
          openedAt: now,
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        recentItemsStoreProvider.overrideWithValue(store),
        projectsStreamProvider(includeArchived: false).overrideWith(
          (ref) => Stream.value([
            Project(
              id: 'p-1',
              name: 'Recent Alpha',
              isInbox: false,
              createdBy: 'human',
              version: 1,
              createdAt: now,
              updatedAt: now,
            ),
            Project(
              id: 'p-2',
              name: 'Beta Roadmap',
              isInbox: false,
              createdBy: 'human',
              version: 1,
              createdAt: now,
              updatedAt: now,
            ),
          ]),
        ),
        activeTasksProvider.overrideWith(
          (ref) => Stream.value(const <ActiveTask>[]),
        ),
        recentNotesProvider(includeArchivedProjects: false)
            .overrideWith((ref) => Stream.value(const <NoteSummary>[])),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NotTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showQuickSwitcherSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.recentlyOpenedTitle), findsOneWidget);
    expect(find.text('Recent Alpha'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'beta');
    await tester.pumpAndSettle();

    expect(find.text('Beta Roadmap'), findsOneWidget);
    expect(find.text('Recent Alpha'), findsNothing);
  });
}
