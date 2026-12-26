import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/not_badge.dart';
import 'package:not_mobile/core/widgets/not_card.dart';
import 'package:not_mobile/core/widgets/not_empty_state.dart';
import 'package:not_mobile/core/widgets/not_progress_bar.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/projects/data/project_task_counts.dart';
import 'package:not_mobile/features/projects/providers/projects_providers.dart';
import 'package:not_mobile/features/projects/ui/projects_screen.dart';

Project _project({
  required String id,
  required String name,
  String? icon,
  bool isInbox = false,
  DateTime? pinnedAt,
  DateTime? archivedAt,
  String createdBy = 'human',
  String? createdByLabel,
}) {
  final now = DateTime.utc(2026, 12, 26, 7, 0);
  return Project(
    id: id,
    name: name,
    icon: icon,
    isInbox: isInbox,
    pinnedAt: pinnedAt,
    archivedAt: archivedAt,
    createdBy: createdBy,
    createdByLabel: createdByLabel,
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
}

Widget _wrapScreen({
  required Stream<List<Project>> projectsStream,
  Map<String, ProjectTaskCounts> counts = const {},
  ThemeData? theme,
  double textScale = 1.0,
  Size viewport = const Size(360, 800),
}) {
  final container = ProviderContainer(
    overrides: [
      projectsStreamProvider(includeArchived: true)
          .overrideWith((ref) => projectsStream),
      projectTaskCountsProvider.overrideWith((ref) => Stream.value(counts)),
    ],
  );
  addTearDown(container.dispose);

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: theme ?? NotTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: viewport,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: const Scaffold(body: ProjectsScreen()),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'renders loading indicator, error state with retry, and empty state with Create project CTA',
    (tester) async {
      final loadingController = StreamController<List<Project>>();
      addTearDown(loadingController.close);

      await tester.pumpWidget(
        _wrapScreen(projectsStream: loadingController.stream),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpWidget(
        _wrapScreen(projectsStream: Stream.error(StateError('boom'))),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.retry), findsOneWidget);

      await tester.pumpWidget(
        _wrapScreen(projectsStream: Stream.value(const <Project>[])),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NotEmptyState), findsOneWidget);
      expect(find.text(AppStrings.emptyProjectsTitle), findsOneWidget);
      expect(find.text(AppStrings.createProject), findsOneWidget);
    },
  );

  testWidgets(
    'renders neutral NotCards with status count chips, agent badge, and progress bar',
    (tester) async {
      final now = DateTime.utc(2026, 12, 26, 7, 0);
      final projects = [
        _project(id: 'p_inbox', name: 'General', isInbox: true),
        _project(
          id: 'p_pinned',
          name: 'Thesis Draft',
          pinnedAt: now,
          createdBy: 'agent',
          createdByLabel: 'claude-code',
        ),
      ];
      final counts = {
        'p_inbox': const ProjectTaskCounts(todo: 2, doing: 1, done: 1),
        'p_pinned': const ProjectTaskCounts(todo: 3, doing: 0, done: 3),
      };

      await tester.pumpWidget(
        _wrapScreen(projectsStream: Stream.value(projects), counts: counts),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotCard), findsNWidgets(2));
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Thesis Draft'), findsOneWidget);
      expect(find.text('claude-code'), findsOneWidget);
      expect(find.byType(NotBadge), findsWidgets);
      expect(find.byType(NotProgressBar), findsNWidgets(2));
    },
  );

  testWidgets(
    'filters projects by search and All, Pinned, Archived chips and clears filters',
    (tester) async {
      final now = DateTime.utc(2026, 12, 26, 7, 0);
      final projects = [
        _project(id: 'p_inbox', name: 'General', isInbox: true),
        _project(id: 'p_pinned', name: 'Pinned Course', pinnedAt: now),
        _project(id: 'p_archived', name: 'Old Thesis', archivedAt: now),
      ];

      await tester.pumpWidget(
        _wrapScreen(projectsStream: Stream.value(projects)),
      );
      await tester.pumpAndSettle();

      expect(find.text('General'), findsOneWidget);
      expect(find.text('Pinned Course'), findsOneWidget);
      expect(find.text('Old Thesis'), findsNothing);

      await tester.tap(find.text(AppStrings.filterPinned));
      await tester.pumpAndSettle();
      expect(find.text('Pinned Course'), findsOneWidget);
      expect(find.text('General'), findsNothing);

      await tester.tap(find.text(AppStrings.filterArchived));
      await tester.pumpAndSettle();
      expect(find.text('Old Thesis'), findsOneWidget);
      expect(find.text('Pinned Course'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nonexistent');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noMatchingProjectsTitle), findsOneWidget);

      await tester.tap(find.text(AppStrings.clearFilters));
      await tester.pumpAndSettle();
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Pinned Course'), findsOneWidget);
    },
  );

  testWidgets('opens ProjectActionsSheet on overflow tap', (tester) async {
    final projects = [
      _project(id: 'p_inbox', name: 'General', isInbox: true),
      _project(id: 'p_1', name: 'Side Project'),
    ];

    await tester.pumpWidget(
      _wrapScreen(projectsStream: Stream.value(projects)),
    );
    await tester.pumpAndSettle();

    final overflowButtons = find.byIcon(LucideIcons.ellipsisVertical);
    await tester.tap(overflowButtons.last);
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.renameProject), findsOneWidget);
    expect(find.text(AppStrings.archive), findsOneWidget);
    expect(find.text(AppStrings.delete), findsOneWidget);
  });

  testWidgets(
    'renders cleanly without overflow at 360x800 in Light and Dark at 1.3x',
    (tester) async {
      final now = DateTime.utc(2026, 12, 26, 7, 0);
      final projects = [
        _project(
          id: 'p_long',
          name: 'Very Long Distributed Systems Thesis Project Name 2026',
          pinnedAt: now,
          createdBy: 'agent',
          createdByLabel: 'research-agent-long-name',
        ),
      ];
      final counts = {
        'p_long': const ProjectTaskCounts(todo: 14, doing: 5, done: 22),
      };

      for (final theme in [NotTheme.light(), NotTheme.dark()]) {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapScreen(
            projectsStream: Stream.value(projects),
            counts: counts,
            theme: theme,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'offers View archived when only archived projects exist instead of dead Clear filters',
    (tester) async {
      final now = DateTime.utc(2026, 12, 26, 7, 0);
      final projects = [
        _project(id: 'p_archived', name: 'Old Course', archivedAt: now),
      ];

      await tester.pumpWidget(
        _wrapScreen(projectsStream: Stream.value(projects)),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.viewArchived), findsOneWidget);
      expect(find.text(AppStrings.clearFilters), findsNothing);

      await tester.tap(find.text(AppStrings.viewArchived));
      await tester.pumpAndSettle();

      expect(find.text('Old Course'), findsOneWidget);
    },
  );

  testWidgets('shows confirmation dialog before signing out', (tester) async {
    await tester.pumpWidget(
      _wrapScreen(projectsStream: Stream.value(const <Project>[])),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(AppStrings.signOut));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.signOutConfirmTitle), findsOneWidget);
    expect(find.text(AppStrings.signOutConfirmBody), findsOneWidget);

    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.signOutConfirmTitle), findsNothing);
  });
}
