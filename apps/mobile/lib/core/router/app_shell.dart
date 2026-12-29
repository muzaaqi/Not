import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/app_strings.dart';
import '../theme/theme.dart';
import '../widgets/widgets.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    this.onAddPressed,
    this.addSemanticLabel = AppStrings.quickCapture,
  });

  static const double bottomClearance = 104;

  final StatefulNavigationShell navigationShell;
  final VoidCallback? onAddPressed;
  final String addSemanticLabel;

  static const List<NotNavDestination> _destinations = [
    NotNavDestination(
      label: AppStrings.navProjects,
      icon: LucideIcons.folderKanban,
    ),
    NotNavDestination(label: AppStrings.navActive, icon: LucideIcons.listTodo),
    NotNavDestination(
      label: AppStrings.navNotes,
      icon: LucideIcons.notebookPen,
    ),
    NotNavDestination(label: AppStrings.searchTitle, icon: LucideIcons.search),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: context.colorScheme.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                NotSpacing.lg,
                NotSpacing.sm,
                NotSpacing.lg,
                0,
              ),
              child: NotSyncStatusBanner(),
            ),
            Expanded(child: navigationShell),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.sm,
            NotSpacing.lg,
            NotSpacing.md,
          ),
          child: NotFloatingNav(
            destinations: _destinations,
            selectedIndex: navigationShell.currentIndex,
            onSelect: (index) {
              navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              );
            },
            onAddPressed: onAddPressed ?? () {},
            addSemanticLabel: addSemanticLabel,
          ),
        ),
      ),
    );
  }
}
