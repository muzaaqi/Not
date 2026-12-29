import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:not_mobile/core/api/api_error.dart';
import 'package:not_mobile/core/strings/app_strings.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/features/settings/data/agent_activity_model.dart';
import 'package:not_mobile/features/settings/data/agent_activity_repository.dart';
import 'package:not_mobile/features/settings/providers/settings_providers.dart';
import 'package:not_mobile/features/settings/ui/agent_activity_screen.dart';

class _MockAgentActivityRepository extends Mock
    implements AgentActivityRepository {}

void main() {
  final sampleEntry = AgentActivityItem(
    id: 'act_1',
    apiKeyId: 'key_1',
    apiKeyLabel: 'claude-code',
    projectId: 'proj_1',
    entityType: AgentActivityEntityType.task,
    entityId: 'task_1',
    action: AgentActivityAction.createTask,
    afterSnapshot: const {'title': 'Draft API spec'},
    createdAt: DateTime.utc(2026, 12, 29, 5, 0),
  );

  Widget wrap(
    _MockAgentActivityRepository repo, {
    ThemeData? theme,
    Size viewport = const Size(360, 800),
    double textScale = 1.0,
  }) {
    final container = ProviderContainer(
      overrides: [agentActivityRepositoryProvider.overrideWithValue(repo)],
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
          child: const AgentActivityScreen(),
        ),
      ),
    );
  }

  testWidgets('shows empty state when no agent activity exists', (
    tester,
  ) async {
    final repo = _MockAgentActivityRepository();
    when(() => repo.list()).thenAnswer((_) async => const []);

    await tester.pumpWidget(wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.emptyAgentActivityTitle), findsOneWidget);
  });

  testWidgets('shows error state with Retry on failure', (tester) async {
    final repo = _MockAgentActivityRepository();
    var calls = 0;
    when(() => repo.list()).thenAnswer((_) async {
      calls += 1;
      if (calls == 1) {
        throw const NetworkError(AppStrings.errorNetwork);
      }
      return [sampleEntry];
    });

    await tester.pumpWidget(wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.errorLoadAgentActivity), findsOneWidget);
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    expect(find.textContaining('claude-code'), findsOneWidget);
  });

  testWidgets('reverts an activity entry after confirmation', (tester) async {
    final repo = _MockAgentActivityRepository();
    var current = sampleEntry;
    when(() => repo.list()).thenAnswer((_) async => [current]);
    when(() => repo.revert('act_1')).thenAnswer((_) async {
      current = sampleEntry.copyWith(revertedAt: DateTime.utc(2026, 12, 29, 6));
      return current;
    });

    await tester.pumpWidget(wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.agentActivityRevert), findsOneWidget);
    await tester.tap(find.text(AppStrings.agentActivityRevert));
    await tester.pumpAndSettle();

    expect(
      find.text(AppStrings.agentActivityRevertConfirmTitle),
      findsOneWidget,
    );
    final dialogRevert = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(AppStrings.agentActivityRevert),
    );
    await tester.tap(dialogRevert);
    await tester.pumpAndSettle();

    verify(() => repo.revert('act_1')).called(1);
    expect(find.text(AppStrings.agentActivityReverted), findsOneWidget);
  });

  testWidgets('renders localized labels for all typed agent actions', (
    tester,
  ) async {
    final repo = _MockAgentActivityRepository();
    when(() => repo.list()).thenAnswer(
      (_) async => [
        for (final (index, action) in [
          AgentActivityAction.createTask,
          AgentActivityAction.updateTask,
          AgentActivityAction.createNote,
          AgentActivityAction.appendToNote,
          AgentActivityAction.linkTaskNote,
        ].indexed)
          AgentActivityItem(
            id: 'act_$index',
            projectId: 'proj_1',
            entityType: AgentActivityEntityType.task,
            entityId: 'ent_$index',
            action: action,
            createdAt: DateTime.utc(2026, 12, 29, 5, index),
          ),
      ],
    );

    await tester.pumpWidget(wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.agentActionCreateTask), findsOneWidget);
    expect(find.text(AppStrings.agentActionUpdateTask), findsOneWidget);
    expect(find.text(AppStrings.agentActionCreateNote), findsOneWidget);
    expect(find.text(AppStrings.agentActionAppendNote), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(AppStrings.agentActionLinkTaskNote),
      200,
    );
    expect(find.text(AppStrings.agentActionLinkTaskNote), findsOneWidget);
  });

  for (final (label, theme) in [
    ('Light', NotTheme.light()),
    ('Dark', NotTheme.dark()),
  ]) {
    testWidgets('renders cleanly at 360x800 in $label at 1.3x font scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _MockAgentActivityRepository();
      when(() => repo.list()).thenAnswer((_) async => [sampleEntry]);

      await tester.pumpWidget(wrap(repo, theme: theme, textScale: 1.3));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
