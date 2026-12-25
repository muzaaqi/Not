import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_engine.dart';
import 'project_model.dart';

class ProjectsRepository {
  ProjectsRepository({
    required this.database,
    required this.syncEngine,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase database;
  final SyncEngine syncEngine;
  final Uuid _uuid;

  Stream<List<Project>> watchProjects({bool includeArchived = false}) {
    return database
        .watchProjects(includeArchived: includeArchived)
        .map((rows) => rows.map(_toDomain).toList());
  }

  Future<Project> createProject({required String name, String? icon}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Project name cannot be empty');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final payload = <String, Object?>{'name': trimmed, 'icon': ?icon};

    await database.transaction(() async {
      await database.upsertProject(
        id: id,
        name: trimmed,
        icon: icon,
        isInbox: false,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: id,
        operation: 'create',
        payloadJson: jsonEncode(payload),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
    return Project(
      id: id,
      name: trimmed,
      icon: icon,
      isInbox: false,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      hasPendingSync: true,
    );
  }

  Future<void> updateProject({
    required String projectId,
    String? name,
    ({String? value})? icon,
    bool? pinned,
    bool? archived,
  }) async {
    final existing = await database.getProjectById(projectId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    if (existing.isInbox && archived == true) {
      throw StateError(AppStrings.generalProtectedError);
    }
    if (existing.archivedAt != null && archived != false) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }

    final trimmedName = name?.trim();
    if (name != null && (trimmedName == null || trimmedName.isEmpty)) {
      throw ArgumentError.value(name, 'name', 'Project name cannot be empty');
    }

    final now = DateTime.now().toUtc();
    final nextIcon = icon != null ? icon.value : existing.icon;
    final nextPinnedAt = pinned == null
        ? existing.pinnedAt
        : (pinned ? (existing.pinnedAt ?? now) : null);
    final nextArchivedAt = archived == null
        ? existing.archivedAt
        : (archived ? (existing.archivedAt ?? now) : null);

    final payload = <String, Object?>{
      'name': ?trimmedName,
      if (icon != null) 'icon': icon.value,
      'pinned': ?pinned,
      'archived': ?archived,
    };

    await database.transaction(() async {
      await database.upsertProject(
        id: existing.id,
        name: trimmedName ?? existing.name,
        icon: nextIcon,
        isInbox: existing.isInbox,
        pinnedAt: nextPinnedAt,
        archivedAt: nextArchivedAt,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: existing.id,
        operation: 'update',
        expectedVersion: existing.version,
        payloadJson: jsonEncode(payload),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> deleteProject(String projectId) async {
    final existing = await database.getProjectById(projectId);
    if (existing == null) {
      return;
    }
    if (existing.isInbox) {
      throw StateError(AppStrings.generalProtectedError);
    }
    final now = DateTime.now().toUtc();

    await database.transaction(() async {
      await database.upsertProject(
        id: existing.id,
        name: existing.name,
        icon: existing.icon,
        isInbox: existing.isInbox,
        pinnedAt: existing.pinnedAt,
        archivedAt: existing.archivedAt,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        deletedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'projects',
        entityId: existing.id,
        operation: 'delete',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({'expected_version': existing.version}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Project _toDomain(LocalProject row) {
    return Project(
      id: row.id,
      name: row.name,
      icon: row.icon,
      isInbox: row.isInbox,
      pinnedAt: row.pinnedAt,
      archivedAt: row.archivedAt,
      createdBy: row.createdBy,
      createdByLabel: row.createdByLabel,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      hasPendingSync: row.syncState != SyncState.synced.name,
    );
  }
}
