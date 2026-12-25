import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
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
        (table) => OrderingTerm.desc(table.pinnedAt),
        (table) => OrderingTerm.desc(table.updatedAt),
        (table) => OrderingTerm.desc(table.id),
      ]);
    return query.watch();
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
    DateTime? pinnedAt,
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
        pinnedAt: Value(pinnedAt),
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
