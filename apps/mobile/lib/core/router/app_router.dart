import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/auth/data/auth_models.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../../features/auth/ui/splash_screen.dart';
import '../../features/auth/ui/welcome_sign_in_screen.dart';
import '../../features/notes/ui/create_note_sheet.dart';
import '../../features/notes/ui/note_editor_screen.dart';
import '../../features/notes/ui/notes_screen.dart';
import '../../features/projects/data/project_model.dart';
import '../../features/projects/providers/projects_providers.dart';
import '../../features/projects/ui/project_form_sheet.dart';
import '../../features/projects/ui/projects_screen.dart';
import '../../features/tasks/providers/board_ui_providers.dart';
import '../../features/tasks/ui/active_tasks_screen.dart';
import '../../features/tasks/ui/add_task_sheet.dart';
import '../../features/tasks/ui/project_board_screen.dart';
import '../../features/tasks/ui/quick_capture_sheet.dart';
import '../strings/app_strings.dart';
import 'app_routes.dart';
import 'app_shell.dart';

part 'app_router.g.dart';

class _AuthRouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final refreshNotifier = _AuthRouterRefreshNotifier();
  ref.listen(authControllerProvider, (_, _) => refreshNotifier.refresh());

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final location = state.matchedLocation;

      if (authState.hasError) {
        return location == AppRoutes.welcome ? null : AppRoutes.welcome;
      }

      if (authState.isLoading) {
        if (!authState.hasValue) {
          return location == AppRoutes.splash ? null : AppRoutes.splash;
        }
        if (location == AppRoutes.welcome) {
          return null;
        }
      }

      final isAuthenticated = authState.value is AuthenticatedState;
      if (isAuthenticated) {
        if (location == AppRoutes.splash || location == AppRoutes.welcome) {
          return AppRoutes.projects;
        }
        return null;
      }

      if (location == AppRoutes.welcome) {
        return null;
      }
      return AppRoutes.welcome;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeSignInScreen(),
      ),
      GoRoute(
        path: '${AppRoutes.notes}/:noteId',
        builder: (context, state) {
          return NoteEditorScreen(noteId: state.pathParameters['noteId']!);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return Consumer(
            builder: (consumerContext, shellRef, _) {
              final projectId = state.pathParameters['projectId'];
              final location = state.matchedLocation;
              final isProjectsRoot =
                  navigationShell.currentIndex == 0 &&
                  location == AppRoutes.projects;
              final isActiveTab = navigationShell.currentIndex == 1;
              final isNotesTab = navigationShell.currentIndex == 2;
              final currentSection = shellRef.watch(
                activeProjectSectionProvider,
              );

              final (addLabel, onAdd) = isProjectsRoot
                  ? (
                      AppStrings.createProject,
                      () => showCreateProjectSheet(consumerContext),
                    )
                  : projectId != null
                  ? currentSection == ProjectSection.notes
                        ? (
                            AppStrings.createNote,
                            () {
                              final projects =
                                  shellRef
                                      .read(
                                        projectsStreamProvider(
                                          includeArchived: true,
                                        ),
                                      )
                                      .value ??
                                  const <Project>[];
                              final isArchived = projects.any(
                                (project) =>
                                    project.id == projectId &&
                                    project.archivedAt != null,
                              );
                              if (isArchived) {
                                showQuickCaptureSheet(consumerContext);
                                return;
                              }
                              showCreateNoteSheet(
                                consumerContext,
                                initialProjectId: projectId,
                              );
                            },
                          )
                        : (
                            AppStrings.addTask,
                            () {
                              final projects =
                                  shellRef
                                      .read(
                                        projectsStreamProvider(
                                          includeArchived: true,
                                        ),
                                      )
                                      .value ??
                                  const <Project>[];
                              final isArchived = projects.any(
                                (project) =>
                                    project.id == projectId &&
                                    project.archivedAt != null,
                              );
                              if (isArchived) {
                                showQuickCaptureSheet(consumerContext);
                                return;
                              }
                              showAddTaskSheet(
                                consumerContext,
                                projectId: projectId,
                                initialStatus: shellRef.read(
                                  activeBoardStatusProvider,
                                ),
                              );
                            },
                          )
                  : isActiveTab
                  ? (
                      AppStrings.addTask,
                      () => showQuickCaptureSheet(consumerContext),
                    )
                  : isNotesTab
                  ? (
                      AppStrings.createNote,
                      () => showCreateNoteSheet(consumerContext),
                    )
                  : (
                      AppStrings.quickCapture,
                      () => showQuickCaptureSheet(consumerContext),
                    );

              return AppShell(
                navigationShell: navigationShell,
                onAddPressed: onAdd,
                addSemanticLabel: addLabel,
              );
            },
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.projects,
                builder: (context, state) => const ProjectsScreen(),
                routes: [
                  GoRoute(
                    path: ':projectId',
                    builder: (context, state) {
                      return ProjectBoardScreen(
                        projectId: state.pathParameters['projectId']!,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.active,
                builder: (context, state) => const ActiveTasksScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.notes,
                builder: (context, state) => const NotesScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
}
