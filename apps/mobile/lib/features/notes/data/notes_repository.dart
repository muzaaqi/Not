import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:not_api_client/not_api_client.dart';
import 'package:uuid/uuid.dart';

import '../../../core/api/api_error.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/not_card_color.dart';
import 'note_model.dart';

class NotesRepository {
  NotesRepository({
    required this.database,
    required this.syncEngine,
    required this.apiClient,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final AppDatabase database;
  final SyncEngine syncEngine;
  final ApiClient apiClient;
  final Uuid _uuid;

  Stream<List<NoteSummary>> watchRecentNotes({
    bool includeArchivedProjects = false,
  }) {
    return database
        .watchRecentNotes(includeArchivedProjects: includeArchivedProjects)
        .map((rows) => rows.map(_toSummary).toList());
  }

  Stream<List<NoteSummary>> watchProjectNotes(String projectId) {
    return database
        .watchProjectNotes(projectId)
        .map((rows) => rows.map(_toSummary).toList());
  }

  Stream<List<TaskNoteLink>> watchTaskLinks(String taskId) {
    return database
        .watchLinksForTask(taskId)
        .map((rows) => rows.map(_toLink).toList());
  }

  Stream<NoteDetail?> watchNoteDetail(String noteId) {
    return database.watchNoteById(noteId).map((row) {
      if (row == null) {
        return null;
      }
      final hasFullBody = row.bodyMarkdown != null;
      return _toDetail(
        row,
        row.bodyMarkdown ?? row.bodyPreview,
        isBodyLoaded: hasFullBody,
      );
    });
  }

  Stream<List<TaskNoteLink>> watchNoteLinks(String noteId) {
    return database
        .watchLinksForNote(noteId)
        .map((rows) => rows.map(_toLink).toList());
  }

  Stream<Map<String, int>> watchAllNoteLinkCounts() {
    return database.watchAllNoteLinkCounts();
  }

  Future<NoteDetail?> getNoteDetail(String noteId) async {
    final local = await database.getNoteById(noteId);
    if (local != null && local.bodyMarkdown != null) {
      return _toDetail(local, local.bodyMarkdown!);
    }
    try {
      final remote = await apiClient.getNotesByNoteId(noteId: noteId);
      final preview = _previewFromMarkdown(remote.bodyMarkdown);
      final hasPending = await database.hasPendingOutboxForEntity(
        'notes',
        noteId,
      );
      if (hasPending && local != null) {
        await database.upsertNote(
          id: local.id,
          projectId: local.projectId,
          title: local.title,
          bodyPreview: local.bodyPreview,
          bodyMarkdown: remote.bodyMarkdown,
          color: local.color,
          pinnedAt: local.pinnedAt,
          isContext: local.isContext,
          createdBy: local.createdBy,
          createdByLabel: local.createdByLabel,
          version: local.version,
          createdAt: local.createdAt,
          updatedAt: local.updatedAt,
          syncState: SyncState.pending,
        );
        return _toDetail(local, remote.bodyMarkdown);
      }
      await database.upsertNote(
        id: remote.id,
        projectId: remote.projectId,
        title: remote.title,
        bodyPreview: preview,
        bodyMarkdown: remote.bodyMarkdown,
        color: remote.color?.toJson(),
        pinnedAt: remote.pinnedAt,
        isContext: remote.isContext,
        createdBy: remote.createdBy.toJson(),
        createdByLabel: remote.createdByLabel,
        version: remote.version,
        createdAt: remote.createdAt,
        updatedAt: remote.updatedAt,
        syncState: SyncState.synced,
      );
      return NoteDetail(
        id: remote.id,
        projectId: remote.projectId,
        title: remote.title,
        bodyMarkdown: remote.bodyMarkdown,
        color: NotCardColor.fromWire(remote.color?.toJson()),
        pinnedAt: remote.pinnedAt,
        isContext: remote.isContext,
        createdBy: remote.createdBy.toJson(),
        createdByLabel: remote.createdByLabel,
        version: remote.version,
        createdAt: remote.createdAt,
        updatedAt: remote.updatedAt,
      );
    } on DioException catch (error) {
      final mapped = ApiError.fromDioException(error);
      if (local != null && mapped is NetworkError) {
        return _toDetail(local, local.bodyPreview, isBodyLoaded: false);
      }
      if (mapped is NotFoundError) {
        return null;
      }
      rethrow;
    }
  }

  Future<NoteDetail> createNote({
    required String projectId,
    required String title,
    String bodyMarkdown = '',
    NotCardColor? color,
    bool pinned = false,
    bool isContext = false,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Note title cannot be empty');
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
    final preview = _previewFromMarkdown(bodyMarkdown);
    await database.transaction(() async {
      if (isContext) {
        await database.clearProjectContextNote(projectId, exceptNoteId: id);
      }
      await database.upsertNote(
        id: id,
        projectId: projectId,
        title: trimmed,
        bodyPreview: preview,
        bodyMarkdown: bodyMarkdown,
        color: color?.wireValue,
        pinnedAt: pinned ? now : null,
        isContext: isContext,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'notes',
        entityId: id,
        operation: 'create',
        payloadJson: jsonEncode({
          'project_id': projectId,
          'title': trimmed,
          'body_markdown': bodyMarkdown,
          if (color != null) 'color': color.wireValue,
          'pinned': pinned,
          if (isContext) 'is_context': isContext,
        }),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
    return NoteDetail(
      id: id,
      projectId: projectId,
      title: trimmed,
      bodyMarkdown: bodyMarkdown,
      color: color,
      pinnedAt: pinned ? now : null,
      isContext: isContext,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
      hasPendingSync: true,
    );
  }

  Future<({NoteDetail note, TaskNoteLink link})> createNoteFromTask({
    required String taskId,
    required String title,
    String bodyMarkdown = '',
    bool pinned = false,
    bool triggerSync = true,
  }) async {
    final task = await database.getTaskById(taskId);
    if (task == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    final project = await database.getProjectById(task.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Note title cannot be empty');
    }

    final now = DateTime.now().toUtc();
    final noteId = _uuid.v4();
    final linkId = _uuid.v4();
    final preview = _previewFromMarkdown(bodyMarkdown);

    await database.transaction(() async {
      await database.upsertNote(
        id: noteId,
        projectId: task.projectId,
        title: trimmed,
        bodyPreview: preview,
        bodyMarkdown: bodyMarkdown,
        pinnedAt: pinned ? now : null,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.upsertLink(
        id: linkId,
        projectId: task.projectId,
        taskId: task.id,
        noteId: noteId,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'tasks',
        entityId: task.id,
        operation: 'create_note',
        payloadJson: jsonEncode({
          'task_id': task.id,
          'local_note_id': noteId,
          'local_link_id': linkId,
          'title': trimmed,
          'body_markdown': bodyMarkdown,
          'pinned': pinned,
        }),
        createdAt: now,
      );
    });

    if (triggerSync) {
      unawaited(syncEngine.syncNow());
    }
    return (
      note: NoteDetail(
        id: noteId,
        projectId: task.projectId,
        title: trimmed,
        bodyMarkdown: bodyMarkdown,
        pinnedAt: pinned ? now : null,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        hasPendingSync: true,
      ),
      link: TaskNoteLink(
        id: linkId,
        projectId: task.projectId,
        taskId: task.id,
        noteId: noteId,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> updateNote({
    required String noteId,
    String? title,
    String? bodyMarkdown,
    NotCardColor? color,
    bool clearColor = false,
    bool? pinned,
    bool? isContext,
  }) async {
    final existing = await database.getNoteById(noteId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final trimmedTitle = title?.trim();
    if (title != null && (trimmedTitle == null || trimmedTitle.isEmpty)) {
      throw ArgumentError.value(title, 'title', 'Note title cannot be empty');
    }

    final now = DateTime.now().toUtc();
    final hasColorUpdate = clearColor || color != null;
    final nextColor = clearColor ? null : (color?.wireValue ?? existing.color);
    final nextBody = bodyMarkdown ?? existing.bodyMarkdown;
    final nextPreview = bodyMarkdown != null
        ? _previewFromMarkdown(bodyMarkdown)
        : existing.bodyPreview;
    final nextPinnedAt = pinned == null
        ? existing.pinnedAt
        : (pinned ? (existing.pinnedAt ?? now) : null);
    final nextIsContext = isContext ?? existing.isContext;

    await database.transaction(() async {
      if (isContext == true) {
        await database.clearProjectContextNote(
          existing.projectId,
          exceptNoteId: existing.id,
        );
      }
      await database.upsertNote(
        id: existing.id,
        projectId: existing.projectId,
        title: trimmedTitle ?? existing.title,
        bodyPreview: nextPreview,
        bodyMarkdown: nextBody,
        color: nextColor,
        pinnedAt: nextPinnedAt,
        isContext: nextIsContext,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'notes',
        entityId: existing.id,
        operation: 'update',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({
          'title': ?trimmedTitle,
          'body_markdown': ?bodyMarkdown,
          if (hasColorUpdate) 'color': nextColor,
          'pinned': ?pinned,
          'is_context': ?isContext,
        }),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> moveNote({
    required String noteId,
    required String targetProjectId,
  }) async {
    final existing = await database.getNoteById(noteId);
    if (existing == null) {
      throw StateError(AppStrings.errorNotFound);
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
      await database.softDeleteLinksForEntity(noteId: noteId, deletedAt: now);
      await database.upsertNote(
        id: existing.id,
        projectId: targetProjectId,
        title: existing.title,
        bodyPreview: existing.bodyPreview,
        bodyMarkdown: existing.bodyMarkdown,
        color: existing.color,
        pinnedAt: existing.pinnedAt,
        isContext: false,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'notes',
        entityId: existing.id,
        operation: 'move',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({'target_project_id': targetProjectId}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> linkTaskAndNote({
    required String taskId,
    required String noteId,
  }) async {
    final task = await database.getTaskById(taskId);
    final note = await database.getNoteById(noteId);
    if (task == null || note == null) {
      throw StateError(AppStrings.errorNotFound);
    }
    if (task.projectId != note.projectId) {
      throw StateError(AppStrings.errorConflict);
    }
    final project = await database.getProjectById(task.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    final linkId = _uuid.v4();
    await database.transaction(() async {
      await database.upsertLink(
        id: linkId,
        projectId: task.projectId,
        taskId: task.id,
        noteId: note.id,
        createdBy: 'human',
        version: 1,
        createdAt: now,
        updatedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'links',
        entityId: linkId,
        operation: 'create',
        payloadJson: jsonEncode({'task_id': task.id, 'note_id': note.id}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> unlinkTaskAndNote(String linkId) async {
    final existing = await database.getLinkById(linkId);
    if (existing == null) {
      return;
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    await database.transaction(() async {
      await database.upsertLink(
        id: existing.id,
        projectId: existing.projectId,
        taskId: existing.taskId,
        noteId: existing.noteId,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        deletedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'links',
        entityId: existing.id,
        operation: 'delete',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({'expected_version': existing.version}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  Future<void> deleteNote(String noteId) async {
    final existing = await database.getNoteById(noteId);
    if (existing == null) {
      return;
    }
    final project = await database.getProjectById(existing.projectId);
    if (project != null && project.archivedAt != null) {
      throw StateError(AppStrings.projectArchivedReadOnlyError);
    }
    final now = DateTime.now().toUtc();
    await database.transaction(() async {
      await database.softDeleteLinksForEntity(noteId: noteId, deletedAt: now);
      await database.upsertNote(
        id: existing.id,
        projectId: existing.projectId,
        title: existing.title,
        bodyPreview: existing.bodyPreview,
        bodyMarkdown: existing.bodyMarkdown,
        color: existing.color,
        pinnedAt: existing.pinnedAt,
        isContext: existing.isContext,
        createdBy: existing.createdBy,
        createdByLabel: existing.createdByLabel,
        version: existing.version,
        createdAt: existing.createdAt,
        updatedAt: now,
        deletedAt: now,
        syncState: SyncState.pending,
      );
      await database.enqueueOutbox(
        entityType: 'notes',
        entityId: existing.id,
        operation: 'delete',
        expectedVersion: existing.version,
        payloadJson: jsonEncode({'expected_version': existing.version}),
        createdAt: now,
      );
    });

    unawaited(syncEngine.syncNow());
  }

  String _previewFromMarkdown(String bodyMarkdown) {
    return bodyMarkdown.length > 240
        ? bodyMarkdown.substring(0, 240)
        : bodyMarkdown;
  }

  NoteSummary _toSummary(LocalNote row) {
    return NoteSummary(
      id: row.id,
      projectId: row.projectId,
      title: row.title,
      bodyPreview: row.bodyPreview,
      color: NotCardColor.fromWire(row.color),
      pinnedAt: row.pinnedAt,
      isContext: row.isContext,
      createdBy: row.createdBy,
      createdByLabel: row.createdByLabel,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      hasPendingSync: row.syncState != SyncState.synced.name,
      hasDiagram: (row.bodyMarkdown ?? row.bodyPreview).contains('```mermaid'),
    );
  }

  NoteDetail _toDetail(
    LocalNote row,
    String bodyMarkdown, {
    bool isBodyLoaded = true,
  }) {
    return NoteDetail(
      id: row.id,
      projectId: row.projectId,
      title: row.title,
      bodyMarkdown: bodyMarkdown,
      color: NotCardColor.fromWire(row.color),
      pinnedAt: row.pinnedAt,
      isContext: row.isContext,
      createdBy: row.createdBy,
      createdByLabel: row.createdByLabel,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      hasPendingSync: row.syncState != SyncState.synced.name,
      isBodyLoaded: isBodyLoaded,
    );
  }

  TaskNoteLink _toLink(LocalTaskNoteLink row) {
    return TaskNoteLink(
      id: row.id,
      projectId: row.projectId,
      taskId: row.taskId,
      noteId: row.noteId,
      createdBy: row.createdBy,
      createdByLabel: row.createdByLabel,
      version: row.version,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
