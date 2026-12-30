import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/not_card_color.dart';
import '../../notes/providers/notes_providers.dart';
import '../../tasks/providers/tasks_providers.dart';
import '../data/project_model.dart';
import '../data/project_task_counts.dart';
import '../data/projects_repository.dart';
import '../data/sample_project_seeder.dart';

part 'projects_providers.g.dart';

@Riverpod(keepAlive: true)
ProjectsRepository projectsRepository(Ref ref) {
  return ProjectsRepository(
    database: ref.watch(appDatabaseProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
}

@Riverpod(keepAlive: true)
SampleProjectSeeder sampleProjectSeeder(Ref ref) {
  return SampleProjectSeeder(
    projectsRepository: ref.watch(projectsRepositoryProvider),
    tasksRepository: ref.watch(tasksRepositoryProvider),
    notesRepository: ref.watch(notesRepositoryProvider),
  );
}

@riverpod
Stream<List<Project>> projectsStream(Ref ref, {bool includeArchived = false}) {
  return ref
      .watch(projectsRepositoryProvider)
      .watchProjects(includeArchived: includeArchived);
}

@riverpod
Stream<Map<String, ProjectTaskCounts>> projectTaskCounts(Ref ref) {
  return ref.watch(projectsRepositoryProvider).watchProjectTaskCounts();
}

@Riverpod(keepAlive: true)
class ProjectsController extends _$ProjectsController {
  @override
  FutureOr<void> build() {}

  Future<Project> createProject({
    required String name,
    String? icon,
    NotCardColor? color,
  }) {
    return ref
        .read(projectsRepositoryProvider)
        .createProject(name: name, icon: icon, color: color);
  }

  Future<void> updateProject({
    required String projectId,
    String? name,
    ({String? value})? icon,
    NotCardColor? color,
    bool clearColor = false,
    bool? pinned,
    bool? archived,
  }) {
    return ref
        .read(projectsRepositoryProvider)
        .updateProject(
          projectId: projectId,
          name: name,
          icon: icon,
          color: color,
          clearColor: clearColor,
          pinned: pinned,
          archived: archived,
        );
  }

  Future<void> deleteProject(String projectId) {
    return ref.read(projectsRepositoryProvider).deleteProject(projectId);
  }
}
