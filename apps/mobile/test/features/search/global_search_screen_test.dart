import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/search/data/search_repository.dart';
import 'package:not_mobile/features/search/ui/global_search_screen.dart';

class _MockSearchRepository extends Mock implements SearchRepository {}

void main() {
  testWidgets(
    'shows empty prompt initially and displays search hits after typing',
    (tester) async {
      final repository = _MockSearchRepository();
      when(() => repository.search(query: 'roadmap')).thenAnswer(
        (_) async => [
          SearchResultItem(
            entityType: SearchEntityType.task,
            id: 'task-1',
            projectId: 'proj-1',
            projectName: 'Not App',
            title: 'Ship roadmap',
            preview: 'Finalize milestones',
            updatedAt: DateTime.utc(2026, 12, 29, 10),
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [searchRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NotTheme.light(),
            home: const Scaffold(body: GlobalSearchScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.emptySearchTitle), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'roadmap');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Ship roadmap'), findsOneWidget);
      expect(find.text('Not App'), findsOneWidget);
    },
  );
}
