import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/not_card_color.dart';
import 'task_model.dart';

class TasksRepository {
  TasksRepository({
    required this.database,
    required this.syncEngine,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  static const int positionStep = 1024;

  final AppDatabase database;
  final SyncEngine syncEngine;
  final Uuid _uuid;

  Stream<List<Task>> watchProjectTasks(String projectId, {TaskStatus? status}) {
    return database
        .watchProjectTasks(projectId, status: status?.name)
        .map((rows) => rows.map(_toDomain).toList());
  }

  Stream<Map<String, int>> watchTaskLinkCounts(String projectId) {
    return database.watchTaskLinkCounts(projectId);
  }

  Stream<Map<String, ({int total, int done})>> watchAllSubtaskCounts() {
    return database.watchAllSubtaskCounts();
  }

  Stream<Map<String, int>> watchAllTaskLinkCounts() {
    return database.watchAllTaskLinkCounts();
  }

  Stream<List<ActiveTask>> watchActiveTasks() {
    return database.watchActiveTasks().map(
      (rows) => rows
          .map(
            (row) => ActiveTask(
              task: _toDomain(row.task),
              projectName: row.projectName,
              projectIcon: row.projectIcon,
            ),
          )
          .toList(),
    );
  }

  Future<Task> createTask({
    required String projectId,
    required String title,
    String description = '',
    TaskStatus status = TaskStatus.todo,
    NotCardColor? color,
    String? parentId,
    bool triggerSync = true,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title cannot be empty');
    }
    final project = await database.getProjectById(projectId);
    if (project == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    if (project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }

    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    var nextPosition = positionStep;

    await database.transaction(() async {
      final existingTasks = await database
          .watchProjectTasks(projectId, status: status.name)
          .first;
      final matchingSiblings = existingTasks.where(
        (task) => task.parentId == parentId,
      );
      final maxPosition = matchingSiblings.fold<int>(
        0,
        (current, task) => task.position > current ? task.position : current,
      );
      nextPosition = maxPosition + positionStep;

      final payload = <String, Object?>{
        'project_id': projectId,
        'title': trimmed,
        'description': description,
        'status': status.name,
        if (color != null) 'color': color.wireValue,
        'parent_id': ?parentId,
        'position': nextPosition,
      };

      await database.upsertTask(
        id: id,
        projectId: projectId,
        parentId: parentId,
        title: trimmed,
        status: status.name,
        description: description,
        color: color?.wireValue,
        position: nextPosition,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: id,
        operation: 'create',
        payloadJson: jsonEncode(payload),
        createdAt: now,
      );
    });

    if (triggerSync) {
      unawaited(syncEngine.syncNow());
    }
    return Task(
      id: id,
      projectId: projectId,
      parentId: parentId,
      title: trimmed,
      status: status,
      description: description,
      color: color,
      position: nextPosition,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      hasPendingSync: true,
    );
  }

  Future<void> advanceStatus(String taskId) async {
    final existing = await database.getTaskById(taskId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    final current = TaskStatus.fromWire(existing.status);
    final next = current.next();
    if (next == current) {
      return;
    }
    await updateTask(taskId: taskId, status: next);
  }

  Future<void> updateTask({
    required String taskId,
    String? title,
    String? description,
    TaskStatus? status,
    NotCardColor? color,
    bool clearColor = false,
    int? position,
  }) async {
    final existing = await database.getTaskById(taskId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }

    final trimmedTitle = title?.trim();
    if (title != null && (trimmedTitle == null || trimmedTitle.isEmpty)) {
      throw ArgumentError.value(title, 'title', 'Task title cannot be empty');
    }

    final now = DateTime.now().toUtc();
    final hasColorUpdate = clearColor || color != null;
    final nextColor = clearColor ? null : (color?.wireValue ?? existing.color);
    final payload = <String, Object?>{
      'title': ?trimmedTitle,
      'description': ?description,
      if (status != null) 'status': status.name,
      if (hasColorUpdate) 'color': nextColor,
      'position': ?position,
    };

    await database.transaction(() async {
      await database.upsertTask(
        id: existing.id,
        projectId: existing.projectId,
        parentId: existing.parentId,
        title: trimmedTitle ?? existing.title,
        status: status?.name ?? existing.status,
        description: description ?? existing.description,
        color: nextColor,
        position: position ?? existing.position,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: existing.id,
        operation: 'update',
        expectedVersion: existing.version,
        payloadJson: jsonEncode(payload),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> reorderTasks({
    required String projectId,
    required TaskStatus status,
    String? parentId,
    required List<Task> orderedTasks,
  }) async {
    if (orderedTasks.isEmpty) {
      return;
    }
    final project = await database.getProjectById(projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    final itemsPayload = <Map<String, Object?>>[];

    await database.transaction(() async {
      for (var index = 0; index < orderedTasks.length; index += 1) {
        final task = orderedTasks[index];
        final nextPosition = (index + 1) * positionStep;
        await database.upsertTask(
          id: task.id,
          projectId: task.projectId,
          parentId: task.parentId,
          title: task.title,
          status: task.status.name,
          description: task.description,
          color: task.color?.wireValue,
          position: nextPosition,
          createdBy: task.createdBy,
          createdByLabel: task.createdByLabel,
          version: task.version,
          createdAt: task.createdAt,
          updatedAt: now,
          syncState: SyncState.pending,
        );
        itemsPayload.add({'id': task.id, 'expected_version': task.version});
      }
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: projectId,
        operation: 'reorder',
        payloadJson: jsonEncode({
          'project_id': projectId,
          'status': status.name,
          'parent_id': ?parentId,
          'items': itemsPayload,
        }),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> moveTask({
    required String taskId,
    required String targetProjectId,
    TaskStatus? status,
    int? position,
  }) async {
    final existing = await database.getTaskById(taskId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    if (existing.parentId != null) {
      throw StateError(AppStrings.errorConflict);
    }
    if (existing.projectId == targetProjectId) {
      throw StateError(AppStrings.errorConflict);
    }
    final sourceProject = await database.getProjectById(existing.projectId);
    if (sourceProject != null && sourceProject.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final targetProject = await database.getProjectById(targetProjectId);
    if (targetProject == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    if (targetProject.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }

    final now = DateTime.now().toUtc();
    await database.transaction(() async {
      await database.softDeleteLinksForEntity(taskId: taskId, deletedAt: now);
      final subtasks = await database.listSubtasks(taskId);
      for (final subtask in subtasks) {
        await database.softDeleteLinksForEntity(
          taskId: subtask.id,
          deletedAt: now,
        );
        await database.upsertTask(
          id: subtask.id,
          projectId: targetProjectId,
          parentId: subtask.parentId,
          title: subtask.title,
          status: subtask.status,
          description: subtask.description,
          color: subtask.color,
          position: subtask.position,
          createdBy: subtask.createdBy,
          createdByLabel: subtask.createdByLabel,
          version: subtask.version,
          createdAt: subtask.createdAt,
          updatedAt: now,
          syncState: SyncState.pending,
        );
      }
      await database.upsertTask(
        id: existing.id,
        projectId: targetProjectId,
        parentId: null,
        title: existing.title,
        status: status?.name ?? existing.status,
        description: existing.description,
        color: existing.color,
        position: position ?? existing.position,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: existing.id,
        operation: 'move',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({
          'target_project_id': targetProjectId,
          if (status != null) 'status': status.name,
          'position': ?position,
        }),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> duplicateTask(String taskId) async {
    final existing = await database.getTaskById(taskId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    await database.enqueueOutbox(
      entityType: 'tasks',
      entityId: existing.id,
      operation: 'duplicate',
      payloadJson: jsonEncode({'task_id': existing.id}),
      createdAt: now,
    );
    unawaited(syncEngine.syncNow());
  }

  Future<void> deleteTask(String taskId) async {
    final existing = await database.getTaskById(taskId);
    if (existing == null) {
      return;
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    await database.transaction(() async {
      await database.cascadeSoftDeleteTask(existing.id, now);
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: existing.id,
        operation: 'delete',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({'expected_version': existing.version}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Task _toDomain(LocalTask row) {
    return Task(
      id: row.id,
      projectId: row.projectId,
      parentId: row.parentId,
      title: row.title,
      status: TaskStatus.fromWire(row.status),
      description: row.description,
      color: NotCardColor.fromWire(row.color),
      position: row.position,
      createdBy: row.createdBy,
      createdByLabel: row.createdByLabel,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      hasPendingSync: row.syncState != SyncState.synced.name,
    );
  }
}
