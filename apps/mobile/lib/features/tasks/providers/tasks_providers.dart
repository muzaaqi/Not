import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/not_card_color.dart';
import '../data/task_model.dart';
import '../data/tasks_repository.dart';

part 'tasks_providers.g.dart';

@Riverpod(keepAlive: true)
TasksRepository tasksRepository(Ref ref) {
  return TasksRepository(
    database: ref.watch(appDatabaseProvider),
    syncEngine: ref.watch(syncEngineProvider),
  );
}

@riverpod
Stream<List<Task>> projectTasks(
  Ref ref,
  String projectId, {
  TaskStatus? status,
}) {
  return ref
      .watch(tasksRepositoryProvider)
      .watchProjectTasks(projectId, status: status);
}

@riverpod
Stream<List<ActiveTask>> activeTasks(Ref ref) {
  return ref.watch(tasksRepositoryProvider).watchActiveTasks();
}

@riverpod
Stream<Map<String, int>> projectTaskLinkCounts(Ref ref, String projectId) {
  return ref.watch(tasksRepositoryProvider).watchTaskLinkCounts(projectId);
}

@riverpod
Stream<Map<String, ({int total, int done})>> allSubtaskCounts(Ref ref) {
  return ref.watch(tasksRepositoryProvider).watchAllSubtaskCounts();
}

@riverpod
Stream<Map<String, int>> allTaskLinkCounts(Ref ref) {
  return ref.watch(tasksRepositoryProvider).watchAllTaskLinkCounts();
}

@Riverpod(keepAlive: true)
class TasksController extends _$TasksController {
  @override
  FutureOr<void> build() {}

  Future<Task> createTask({
    required String projectId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    NotCardColor? color,
    String? parentId,
  }) {
    return ref
        .read(tasksRepositoryProvider)
        .createTask(
          projectId: projectId,
          title: title,
          description: description,
          status: status,
          color: color,
          parentId: parentId,
        );
  }

  Future<void> advanceStatus(String taskId) {
    return ref.read(tasksRepositoryProvider).advanceStatus(taskId);
  }

  Future<void> reorderTasks({
    required String projectId,
    required TaskStatus status,
    String? parentId,
    required List<Task> orderedTasks,
  }) {
    return ref
        .read(tasksRepositoryProvider)
        .reorderTasks(
          projectId: projectId,
          status: status,
          parentId: parentId,
          orderedTasks: orderedTasks,
        );
  }

  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    TaskStatus? status,
    NotCardColor? color,
    bool clearColor = false,
    int? position,
  }) {
    return ref
        .read(tasksRepositoryProvider)
        .updateTask(
          taskId: taskId,
          title: title,
          description: description,
          status: status,
          color: color,
          clearColor: clearColor,
          position: position,
        );
  }

  Future<void> moveTask({
    required String taskId,
    required String targetProjectId,
    TaskStatus? status,
    int? position,
  }) {
    return ref
        .read(tasksRepositoryProvider)
        .moveTask(
          taskId: taskId,
          targetProjectId: targetProjectId,
          status: status,
          position: position,
        );
  }

  Future<void> duplicateTask(String taskId) {
    return ref.read(tasksRepositoryProvider).duplicateTask(taskId);
  }

  Future<void> deleteTask(String taskId) {
    return ref.read(tasksRepositoryProvider).deleteTask(taskId);
  }
}
