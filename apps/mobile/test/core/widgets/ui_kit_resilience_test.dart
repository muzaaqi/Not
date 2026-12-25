import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/sync/sync_status.dart';
import 'package:not_mobile/core/theme/theme.dart';
import 'package:not_mobile/core/widgets/widgets.dart';

Widget _buildShowcase({
  required ThemeData theme,
  required double textScale,
  required bool disableAnimations,
}) {
  return MaterialApp(
    theme: theme,
    builder: (context, child) {
      return MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      );
    },
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(NotSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NotOfflineBanner(
              status: const SyncStatus(isOnline: false, pendingCount: 4),
              onRetry: () {},
            ),
            const SizedBox(height: NotSpacing.md),
            NotOfflineBanner(
              status: const SyncStatus(
                failedCount: 2,
                lastError: 'Server error',
              ),
              onRetry: () {},
            ),
            const SizedBox(height: NotSpacing.md),
            NotCard(
              onTap: () {},
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Project overview'),
                  SizedBox(height: NotSpacing.sm),
                  Wrap(
                    spacing: NotSpacing.xs,
                    runSpacing: NotSpacing.xs,
                    children: [
                      NotBadge(
                        label: 'Todo 4',
                        icon: LucideIcons.circle,
                        variant: NotBadgeVariant.todo,
                      ),
                      NotBadge(
                        label: 'Doing 2',
                        icon: LucideIcons.clock,
                        variant: NotBadgeVariant.doing,
                      ),
                      NotBadge(
                        label: 'Done 6',
                        icon: LucideIcons.circleCheck,
                        variant: NotBadgeVariant.done,
                      ),
                      NotBadge(
                        label: 'agent: sync',
                        icon: LucideIcons.bot,
                        variant: NotBadgeVariant.agent,
                      ),
                    ],
                  ),
                  SizedBox(height: NotSpacing.md),
                  NotProgressBar(value: 0.6, semanticLabel: 'Completion'),
                ],
              ),
            ),
            const SizedBox(height: NotSpacing.md),
            NotButton(
              label: 'Create project',
              icon: LucideIcons.plus,
              expand: true,
              onPressed: () {},
            ),
            const SizedBox(height: NotSpacing.md),
            const NotInput(label: 'Task title', hintText: 'Summarize chapter'),
            const SizedBox(height: NotSpacing.md),
            const NotSearchBar(),
            const SizedBox(height: NotSpacing.md),
            NotFilterBar<String>(
              selected: 'all',
              onSelected: (_) {},
              options: const [
                NotFilterOption(
                  value: 'all',
                  label: 'All',
                  icon: LucideIcons.layers,
                ),
                NotFilterOption(
                  value: 'human',
                  label: 'Human',
                  icon: LucideIcons.user,
                ),
                NotFilterOption(
                  value: 'agent',
                  label: 'Agent',
                  icon: LucideIcons.bot,
                ),
              ],
            ),
            const SizedBox(height: NotSpacing.md),
            NotSegmentedControl<String>(
              selected: 'read',
              onChanged: (_) {},
              segments: const [
                NotSegment(
                  value: 'read',
                  label: 'Read',
                  icon: LucideIcons.bookOpen,
                ),
                NotSegment(
                  value: 'edit',
                  label: 'Edit',
                  icon: LucideIcons.pencil,
                ),
                NotSegment(
                  value: 'source',
                  label: 'Source',
                  icon: LucideIcons.code,
                ),
              ],
            ),
            const SizedBox(height: NotSpacing.md),
            NotEmptyState(
              icon: LucideIcons.folderPlus,
              title: 'No projects yet',
              description: 'Create your first project to organize work.',
              actionLabel: 'Create project',
              onAction: () {},
            ),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(NotSpacing.lg),
        child: NotFloatingNav(
          selectedIndex: 0,
          onSelect: (_) {},
          onAddPressed: () {},
          addSemanticLabel: 'Quick capture',
          destinations: const [
            NotNavDestination(
              label: 'Projects',
              icon: LucideIcons.folderKanban,
            ),
            NotNavDestination(label: 'Active', icon: LucideIcons.listTodo),
            NotNavDestination(label: 'Notes', icon: LucideIcons.notebookPen),
          ],
        ),
      ),
    ),
  );
}

void main() {
  final matrix = <(String, ThemeData, double, bool)>[
    ('light at 360px 1.3x', NotTheme.light(), 1.3, false),
    ('dark at 360px 1.3x', NotTheme.dark(), 1.3, false),
    ('light with reduce motion', NotTheme.light(), 1.0, true),
    ('dark with reduce motion', NotTheme.dark(), 1.0, true),
  ];

  for (final (name, theme, textScale, disableAnimations) in matrix) {
    testWidgets('UI kit renders without overflow in $name', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _buildShowcase(
          theme: theme,
          textScale: textScale,
          disableAnimations: disableAnimations,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }
}
