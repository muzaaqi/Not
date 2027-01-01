import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/projects/data/project_task_counts.dart';
import 'tables.dart';

part 'app_database.g.dart';

class ActiveTaskRow {
  const ActiveTaskRow({
    required this.task,
    required this.projectName,
    this.projectIcon,
  });

  final LocalTask task;
  final String projectName;
  final String? projectIcon;
}

@DriftDatabase(
  tables: [
    LocalProjects,
    LocalTasks,
    LocalNotes,
    LocalTaskNoteLinks,
    OutboxOperations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(localProjects, localProjects.color);
        await migrator.addColumn(localTasks, localTasks.color);
        await migrator.addColumn(localNotes, localNotes.color);
      }
      if (from < 3) {
        await migrator.addColumn(localNotes, localNotes.isContext);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'not_offline_v1',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    );
  }

  Stream<List<LocalProject>> watchProjects({bool includeArchived = false}) {
    final query = select(localProjects)
      ..where((table) {
        final notDeleted = table.deletedAt.isNull();
        if (includeArchived) {
          return notDeleted;
        }
        return notDeleted & table.archivedAt.isNull();
      })
      ..orderBy([
        (table) => OrderingTerm.desc(table.isInbox),
        (table) => OrderingTerm.desc(table.pinnedAt),
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.asc(table.id),
      ]);
    return query.watch();
  }

  Future<LocalProject?> getProjectById(String id) {
    return (select(localProjects)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<void> upsertProject({
    required String id,
    required String name,
    String? icon,
    String? color,
    required bool isInbox,
    DateTime? pinnedAt,
    DateTime? archivedAt,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    SyncState syncState = SyncState.synced,
  }) {
    return into(localProjects).insertOnConflictUpdate(
      LocalProjectsCompanion.insert(
        id: id,
        name: name,
        icon: Value(icon),
        color: Value(color),
        isInbox: Value(isInbox),
        pinnedAt: Value(pinnedAt),
        archivedAt: Value(archivedAt),
        createdBy: createdBy,
        createdByLabel: Value(createdByLabel),
        version: Value(version),
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: Value(deletedAt),
        syncState: Value(syncState.name),
      ),
    );
  }

  Stream<Map<String, ProjectTaskCounts>> watchProjectTaskCounts() {
    final query = select(localTasks)
      ..where((table) => table.deletedAt.isNull() & table.parentId.isNull());
    return query.watch().map((rows) {
      final counts = <String, ({int todo, int doing, int done})>{};
      for (final row in rows) {
        final current = counts[row.projectId] ?? (todo: 0, doing: 0, done: 0);
        counts[row.projectId] = switch (row.status) {
          'todo' => (
            todo: current.todo + 1,
            doing: current.doing,
            done: current.done,
          ),
          'doing' => (
            todo: current.todo,
            doing: current.doing + 1,
            done: current.done,
          ),
          'done' => (
            todo: current.todo,
            doing: current.doing,
            done: current.done + 1,
          ),
          _ => current,
        };
      }
      return {
        for (final entry in counts.entries)
          entry.key: ProjectTaskCounts(
            todo: entry.value.todo,
            doing: entry.value.doing,
            done: entry.value.done,
          ),
      };
    });
  }

  Stream<List<LocalTask>> watchProjectTasks(
    String projectId, {
    String? status,
  }) {
    final query = select(localTasks)
      ..where((table) {
        var predicate =
            table.projectId.equals(projectId) & table.deletedAt.isNull();
        if (status != null) {
          predicate = predicate & table.status.equals(status);
        }
        return predicate;
      })
      ..orderBy([
        (table) => OrderingTerm.asc(table.position),
        (table) => OrderingTerm.asc(table.id),
      ]);
    return query.watch();
  }

  Stream<List<ActiveTaskRow>> watchActiveTasks() {
    final query =
        select(localTasks).join([
            innerJoin(
              localProjects,
              localProjects.id.equalsExp(localTasks.projectId),
            ),
          ])
          ..where(
            localTasks.status.equals('doing') &
                localTasks.parentId.isNull() &
                localTasks.deletedAt.isNull() &
                localProjects.deletedAt.isNull() &
                localProjects.archivedAt.isNull(),
          )
          ..orderBy([
            OrderingTerm.desc(localTasks.updatedAt),
            OrderingTerm.asc(localTasks.id),
          ]);
    return query.watch().map(
      (rows) => rows
          .map(
            (row) => ActiveTaskRow(
              task: row.readTable(localTasks),
              projectName: row.readTable(localProjects).name,
              projectIcon: row.readTable(localProjects).icon,
            ),
          )
          .toList(),
    );
  }

  Future<LocalTask?> getTaskById(String id) {
    return (select(localTasks)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<List<LocalTask>> listSubtasks(String parentId) {
    return (select(localTasks)..where(
          (table) => table.parentId.equals(parentId) & table.deletedAt.isNull(),
        ))
        .get();
  }

  Future<void> upsertTask({
    required String id,
    required String projectId,
    String? parentId,
    required String title,
    required String status,
    required String description,
    String? color,
    required int position,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    SyncState syncState = SyncState.synced,
  }) {
    return into(localTasks).insertOnConflictUpdate(
      LocalTasksCompanion.insert(
        id: id,
        projectId: projectId,
        parentId: Value(parentId),
        title: title,
        status: status,
        description: Value(description),
        color: Value(color),
        position: Value(position),
        createdBy: createdBy,
        createdByLabel: Value(createdByLabel),
        version: Value(version),
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: Value(deletedAt),
        syncState: Value(syncState.name),
      ),
    );
  }

  Stream<List<LocalNote>> watchRecentNotes({
    bool includeArchivedProjects = false,
  }) {
    final query =
        select(localNotes).join([
            innerJoin(
              localProjects,
              localProjects.id.equalsExp(localNotes.projectId),
            ),
          ])
          ..where(
            localNotes.deletedAt.isNull() &
                localProjects.deletedAt.isNull() &
                (includeArchivedProjects
                    ? const Constant(true)
                    : localProjects.archivedAt.isNull()),
          )
          ..orderBy([
            OrderingTerm.desc(localNotes.pinnedAt),
            OrderingTerm.desc(localNotes.updatedAt),
            OrderingTerm.desc(localNotes.id),
          ]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(localNotes)).toList(),
    );
  }

  Stream<List<LocalNote>> watchProjectNotes(String projectId) {
    final query = select(localNotes)
      ..where(
        (table) => table.projectId.equals(projectId) & table.deletedAt.isNull(),
      )
      ..orderBy([
        (table) => OrderingTerm.desc(table.isContext),
        (table) => OrderingTerm.desc(table.pinnedAt),
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.desc(table.id),
      ]);
    return query.watch();
  }

  Future<void> clearProjectContextNote(
    String projectId, {
    String? exceptNoteId,
  }) async {
    await (update(localNotes)..where((table) {
          var predicate =
              table.projectId.equals(projectId) &
              table.isContext.equals(true) &
              table.deletedAt.isNull();
          if (exceptNoteId != null) {
            predicate = predicate & table.id.isNotValue(exceptNoteId);
          }
          return predicate;
        }))
        .write(const LocalNotesCompanion(isContext: Value(false)));
  }

  Stream<LocalNote?> watchNoteById(String id) {
    return (select(localNotes)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .watchSingleOrNull();
  }

  Future<LocalNote?> getNoteById(String id) {
    return (select(localNotes)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<void> upsertNote({
    required String id,
    required String projectId,
    required String title,
    required String bodyPreview,
    String? bodyMarkdown,
    String? color,
    DateTime? pinnedAt,
    bool isContext = false,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    SyncState syncState = SyncState.synced,
  }) {
    return into(localNotes).insertOnConflictUpdate(
      LocalNotesCompanion.insert(
        id: id,
        projectId: projectId,
        title: title,
        bodyPreview: Value(bodyPreview),
        bodyMarkdown: Value(bodyMarkdown),
        color: Value(color),
        pinnedAt: Value(pinnedAt),
        isContext: Value(isContext),
        createdBy: createdBy,
        createdByLabel: Value(createdByLabel),
        version: Value(version),
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: Value(deletedAt),
        syncState: Value(syncState.name),
      ),
    );
  }

  Stream<List<LocalTaskNoteLink>> watchLinksForNote(String noteId) {
    return (select(localTaskNoteLinks)..where(
          (table) => table.noteId.equals(noteId) & table.deletedAt.isNull(),
        ))
        .watch();
  }

  Stream<Map<String, int>> watchAllNoteLinkCounts() {
    final query =
        select(localTaskNoteLinks).join([
          innerJoin(
            localTasks,
            localTasks.id.equalsExp(localTaskNoteLinks.taskId),
          ),
          innerJoin(
            localNotes,
            localNotes.id.equalsExp(localTaskNoteLinks.noteId),
          ),
        ])..where(
          localTasks.deletedAt.isNull() &
              localNotes.deletedAt.isNull() &
              localTaskNoteLinks.deletedAt.isNull(),
        );
    return query.watch().map((rows) {
      final counts = <String, int>{};
      for (final row in rows) {
        final link = row.readTable(localTaskNoteLinks);
        counts[link.noteId] = (counts[link.noteId] ?? 0) + 1;
      }
      return counts;
    });
  }

  Stream<List<LocalTaskNoteLink>> watchLinksForTask(String taskId) {
    return (select(localTaskNoteLinks)..where(
          (table) => table.taskId.equals(taskId) & table.deletedAt.isNull(),
        ))
        .watch();
  }

  Future<LocalTaskNoteLink?> getLinkById(String id) {
    return (select(localTaskNoteLinks)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<void> upsertLink({
    required String id,
    required String projectId,
    required String taskId,
    required String noteId,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? deletedAt,
    SyncState syncState = SyncState.synced,
  }) {
    return into(localTaskNoteLinks).insertOnConflictUpdate(
      LocalTaskNoteLinksCompanion.insert(
        id: id,
        projectId: projectId,
        taskId: taskId,
        noteId: noteId,
        createdBy: createdBy,
        createdByLabel: Value(createdByLabel),
        version: Value(version),
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: Value(deletedAt),
        syncState: Value(syncState.name),
      ),
    );
  }

  Stream<Map<String, ({int total, int done})>> watchAllSubtaskCounts() {
    final query = select(localTasks)
      ..where((table) => table.deletedAt.isNull() & table.parentId.isNotNull());
    return query.watch().map((rows) {
      final counts = <String, ({int total, int done})>{};
      for (final row in rows) {
        final parentId = row.parentId;
        if (parentId == null) {
          continue;
        }
        final current = counts[parentId] ?? (total: 0, done: 0);
        counts[parentId] = (
          total: current.total + 1,
          done: current.done + (row.status == 'done' ? 1 : 0),
        );
      }
      return counts;
    });
  }

  Stream<Map<String, int>> watchAllTaskLinkCounts() {
    final query =
        select(localTaskNoteLinks).join([
          innerJoin(
            localTasks,
            localTasks.id.equalsExp(localTaskNoteLinks.taskId),
          ),
        ])..where(
          localTasks.deletedAt.isNull() & localTaskNoteLinks.deletedAt.isNull(),
        );
    return query.watch().map((rows) {
      final counts = <String, int>{};
      for (final row in rows) {
        final link = row.readTable(localTaskNoteLinks);
        counts[link.taskId] = (counts[link.taskId] ?? 0) + 1;
      }
      return counts;
    });
  }

  Stream<Map<String, int>> watchTaskLinkCounts(String projectId) {
    final query =
        select(localTaskNoteLinks).join([
          innerJoin(
            localTasks,
            localTasks.id.equalsExp(localTaskNoteLinks.taskId),
          ),
        ])..where(
          localTasks.projectId.equals(projectId) &
              localTasks.deletedAt.isNull() &
              localTaskNoteLinks.deletedAt.isNull(),
        );
    return query.watch().map((rows) {
      final counts = <String, int>{};
      for (final row in rows) {
        final link = row.readTable(localTaskNoteLinks);
        counts[link.taskId] = (counts[link.taskId] ?? 0) + 1;
      }
      return counts;
    });
  }

  Future<void> softDeleteLinksForEntity({
    String? taskId,
    String? noteId,
    required DateTime deletedAt,
  }) async {
    if (taskId == null && noteId == null) {
      return;
    }
    await (update(localTaskNoteLinks)..where((table) {
          var predicate = table.deletedAt.isNull();
          if (taskId != null) {
            predicate = predicate & table.taskId.equals(taskId);
          }
          if (noteId != null) {
            predicate = predicate & table.noteId.equals(noteId);
          }
          return predicate;
        }))
        .write(
          LocalTaskNoteLinksCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
            syncState: Value(SyncState.synced.name),
          ),
        );
  }

  Future<int> enqueueOutbox({
    required String entityType,
    required String entityId,
    required String operation,
    required String payloadJson,
    int? expectedVersion,
    required DateTime createdAt,
  }) {
    return into(outboxOperations).insert(
      OutboxOperationsCompanion.insert(
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payloadJson: payloadJson,
        expectedVersion: Value(expectedVersion),
        createdAt: createdAt,
      ),
    );
  }

  Future<List<OutboxOperation>> listPendingOutbox() {
    return (select(outboxOperations)
          ..where((table) => table.status.equals(OutboxStatus.pending.name))
          ..orderBy([(table) => OrderingTerm.asc(table.id)]))
        .get();
  }

  Future<List<OutboxOperation>> listAllOutbox() {
    return (select(
      outboxOperations,
    )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
  }

  Stream<List<OutboxOperation>> watchOutbox() {
    return (select(
      outboxOperations,
    )..orderBy([(table) => OrderingTerm.asc(table.id)])).watch();
  }

  Future<bool> hasPendingOutboxForEntity(
    String entityType,
    String entityId,
  ) async {
    final rows =
        await (select(outboxOperations)
              ..where(
                (table) =>
                    table.entityType.equals(entityType) &
                    table.entityId.equals(entityId) &
                    table.status.isIn([
                      OutboxStatus.pending.name,
                      OutboxStatus.conflict.name,
                      OutboxStatus.failed.name,
                    ]),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  Future<void> markOutboxStatus({
    required int id,
    required OutboxStatus status,
    int? retryCount,
    String? lastError,
  }) {
    return (update(
      outboxOperations,
    )..where((table) => table.id.equals(id))).write(
      OutboxOperationsCompanion(
        status: Value(status.name),
        retryCount: retryCount != null
            ? Value(retryCount)
            : const Value.absent(),
        lastError: Value(lastError),
      ),
    );
  }

  Future<void> resetFailedOutboxToPending() {
    return (update(
      outboxOperations,
    )..where((table) => table.status.equals(OutboxStatus.failed.name))).write(
      OutboxOperationsCompanion(
        status: Value(OutboxStatus.pending.name),
        lastError: const Value(null),
      ),
    );
  }

  Future<void> deleteOutboxOperation(int id) {
    return (delete(
      outboxOperations,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<bool> hasPendingOutboxAfter({
    required String entityType,
    required String entityId,
    required int afterOutboxId,
  }) async {
    final rows =
        await (select(outboxOperations)
              ..where(
                (table) =>
                    table.entityType.equals(entityType) &
                    table.entityId.equals(entityId) &
                    table.id.isBiggerThanValue(afterOutboxId) &
                    table.status.isIn([
                      OutboxStatus.pending.name,
                      OutboxStatus.conflict.name,
                      OutboxStatus.failed.name,
                    ]),
              )
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  Future<bool> hasPendingTaskReorderContaining(String taskId) async {
    final rows =
        await (select(outboxOperations)..where(
              (table) =>
                  table.entityType.equals('tasks') &
                  table.operation.equals('reorder') &
                  table.status.isIn([
                    OutboxStatus.pending.name,
                    OutboxStatus.conflict.name,
                    OutboxStatus.failed.name,
                  ]),
            ))
            .get();
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row.payloadJson);
        if (decoded is Map<Object?, Object?> &&
            decoded['items'] is List<Object?>) {
          final items = decoded['items'] as List<Object?>;
          for (final item in items) {
            if (item is Map<Object?, Object?> && item['id'] == taskId) {
              return true;
            }
          }
        }
      } on FormatException {
        continue;
      }
    }
    return false;
  }

  Future<void> updateQueuedExpectedVersion({
    required String entityType,
    required String entityId,
    required int newVersion,
    required int afterOutboxId,
  }) async {
    final rows =
        await (select(outboxOperations)
              ..where(
                (table) =>
                    table.entityType.equals(entityType) &
                    table.entityId.equals(entityId) &
                    table.id.isBiggerThanValue(afterOutboxId) &
                    table.status.equals(OutboxStatus.pending.name),
              )
              ..orderBy([(table) => OrderingTerm.asc(table.id)]))
            .get();
    if (rows.isEmpty) {
      return;
    }
    final nextOp = rows.first;
    if (nextOp.expectedVersion != null) {
      await (update(outboxOperations)
            ..where((table) => table.id.equals(nextOp.id)))
          .write(OutboxOperationsCompanion(expectedVersion: Value(newVersion)));
    }
  }

  Future<void> remapEntityId({
    required String entityType,
    required String oldId,
    required String newId,
    required int afterOutboxId,
  }) async {
    if (oldId == newId) {
      return;
    }
    await transaction(() async {
      switch (entityType) {
        case 'projects':
          await (delete(
            localProjects,
          )..where((table) => table.id.equals(oldId))).go();
          await (update(localTasks)
                ..where((table) => table.projectId.equals(oldId)))
              .write(LocalTasksCompanion(projectId: Value(newId)));
          await (update(localNotes)
                ..where((table) => table.projectId.equals(oldId)))
              .write(LocalNotesCompanion(projectId: Value(newId)));
          await (update(localTaskNoteLinks)
                ..where((table) => table.projectId.equals(oldId)))
              .write(LocalTaskNoteLinksCompanion(projectId: Value(newId)));
        case 'tasks':
          await (delete(
            localTasks,
          )..where((table) => table.id.equals(oldId))).go();
          await (update(localTasks)
                ..where((table) => table.parentId.equals(oldId)))
              .write(LocalTasksCompanion(parentId: Value(newId)));
          await (update(localTaskNoteLinks)
                ..where((table) => table.taskId.equals(oldId)))
              .write(LocalTaskNoteLinksCompanion(taskId: Value(newId)));
        case 'notes':
          await (delete(
            localNotes,
          )..where((table) => table.id.equals(oldId))).go();
          await (update(localTaskNoteLinks)
                ..where((table) => table.noteId.equals(oldId)))
              .write(LocalTaskNoteLinksCompanion(noteId: Value(newId)));
        case 'links':
          await (delete(
            localTaskNoteLinks,
          )..where((table) => table.id.equals(oldId))).go();
        default:
          break;
      }

      final pendingRows = await (select(
        outboxOperations,
      )..where((table) => table.id.isBiggerThanValue(afterOutboxId))).get();
      for (final row in pendingRows) {
        final nextEntityId = row.entityId == oldId ? newId : row.entityId;
        final nextPayload = _replaceKnownIdFields(
          row.payloadJson,
          oldId: oldId,
          newId: newId,
        );
        if (nextEntityId != row.entityId || nextPayload != row.payloadJson) {
          await (update(
            outboxOperations,
          )..where((table) => table.id.equals(row.id))).write(
            OutboxOperationsCompanion(
              entityId: Value(nextEntityId),
              payloadJson: Value(nextPayload),
            ),
          );
        }
      }
    });
  }

  String _replaceKnownIdFields(
    String payloadJson, {
    required String oldId,
    required String newId,
  }) {
    try {
      final decoded = jsonDecode(payloadJson);
      if (decoded is! Map<String, Object?>) {
        return payloadJson;
      }
      var changed = false;
      for (final key in const [
        'project_id',
        'target_project_id',
        'parent_id',
        'task_id',
        'note_id',
        'local_note_id',
        'local_link_id',
      ]) {
        if (decoded[key] == oldId) {
          decoded[key] = newId;
          changed = true;
        }
      }
      final items = decoded['items'];
      if (items is List<Object?>) {
        for (final item in items) {
          if (item is Map<Object?, Object?> && item['id'] == oldId) {
            item['id'] = newId;
            changed = true;
          }
        }
      }
      return changed ? jsonEncode(decoded) : payloadJson;
    } on FormatException {
      return payloadJson;
    }
  }

  Future<void> cascadeSoftDeleteProject(
    String projectId,
    DateTime deletedAt, {
    bool markProjectPending = true,
  }) async {
    await (update(localTaskNoteLinks)..where(
          (table) =>
              table.projectId.equals(projectId) & table.deletedAt.isNull(),
        ))
        .write(
          LocalTaskNoteLinksCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
            syncState: Value(SyncState.synced.name),
          ),
        );
    await (update(localNotes)..where(
          (table) =>
              table.projectId.equals(projectId) & table.deletedAt.isNull(),
        ))
        .write(
          LocalNotesCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
            syncState: Value(SyncState.synced.name),
          ),
        );
    await (update(localTasks)..where(
          (table) =>
              table.projectId.equals(projectId) & table.deletedAt.isNull(),
        ))
        .write(
          LocalTasksCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
            syncState: Value(SyncState.synced.name),
          ),
        );
    await (update(
      localProjects,
    )..where((table) => table.id.equals(projectId))).write(
      LocalProjectsCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
        syncState: Value(
          markProjectPending ? SyncState.pending.name : SyncState.synced.name,
        ),
      ),
    );
  }

  Future<void> cascadeSoftDeleteTask(String taskId, DateTime deletedAt) async {
    await softDeleteLinksForEntity(taskId: taskId, deletedAt: deletedAt);
    final subtasks = await listSubtasks(taskId);
    for (final subtask in subtasks) {
      await softDeleteLinksForEntity(taskId: subtask.id, deletedAt: deletedAt);
      await (update(
        localTasks,
      )..where((table) => table.id.equals(subtask.id))).write(
        LocalTasksCompanion(
          deletedAt: Value(deletedAt),
          updatedAt: Value(deletedAt),
          syncState: Value(SyncState.synced.name),
        ),
      );
    }
    await (update(localTasks)..where((table) => table.id.equals(taskId))).write(
      LocalTasksCompanion(
        deletedAt: Value(deletedAt),
        updatedAt: Value(deletedAt),
        syncState: Value(SyncState.pending.name),
      ),
    );
  }

  Future<void> reconcileRemoteDeletions({
    required Set<String> activeProjectIds,
    required Map<String, Set<String>> activeTaskIdsByProject,
    required Set<String> activeNoteIds,
    required DateTime deletedAt,
  }) async {
    final allProjects = await (select(
      localProjects,
    )..where((table) => table.deletedAt.isNull())).get();
    for (final project in allProjects) {
      if (activeProjectIds.contains(project.id)) {
        continue;
      }
      if (await hasPendingOutboxForEntity('projects', project.id)) {
        continue;
      }
      await cascadeSoftDeleteProject(
        project.id,
        deletedAt,
        markProjectPending: false,
      );
    }

    final allTasks = await (select(
      localTasks,
    )..where((table) => table.deletedAt.isNull())).get();
    for (final task in allTasks) {
      final projectTasks = activeTaskIdsByProject[task.projectId];
      if (projectTasks != null && projectTasks.contains(task.id)) {
        continue;
      }
      if (await hasPendingOutboxForEntity('tasks', task.id) ||
          await hasPendingTaskReorderContaining(task.id)) {
        continue;
      }
      await softDeleteLinksForEntity(taskId: task.id, deletedAt: deletedAt);
      await (update(
        localTasks,
      )..where((table) => table.id.equals(task.id))).write(
        LocalTasksCompanion(
          deletedAt: Value(deletedAt),
          updatedAt: Value(deletedAt),
          syncState: Value(SyncState.synced.name),
        ),
      );
    }

    final allNotes = await (select(
      localNotes,
    )..where((table) => table.deletedAt.isNull())).get();
    for (final note in allNotes) {
      if (activeNoteIds.contains(note.id)) {
        continue;
      }
      if (await hasPendingOutboxForEntity('notes', note.id)) {
        continue;
      }
      await softDeleteLinksForEntity(noteId: note.id, deletedAt: deletedAt);
      await (update(
        localNotes,
      )..where((table) => table.id.equals(note.id))).write(
        LocalNotesCompanion(
          deletedAt: Value(deletedAt),
          updatedAt: Value(deletedAt),
          syncState: Value(SyncState.synced.name),
        ),
      );
    }
  }

  Future<void> clearAllUserData() {
    return transaction(() async {
      await delete(outboxOperations).go();
      await delete(localTaskNoteLinks).go();
      await delete(localNotes).go();
      await delete(localTasks).go();
      await delete(localProjects).go();
    });
  }
}
