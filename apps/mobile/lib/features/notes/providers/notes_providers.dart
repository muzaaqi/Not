import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_providers.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/not_card_color.dart';
import '../data/note_model.dart';
import '../data/notes_repository.dart';

part 'notes_providers.g.dart';

@Riverpod(keepAlive: true)
NotesRepository notesRepository(Ref ref) {
  return NotesRepository(
    database: ref.watch(appDatabaseProvider),
    syncEngine: ref.watch(syncEngineProvider),
    apiClient: ref.watch(apiClientProvider),
  );
}

@riverpod
Stream<List<NoteSummary>> recentNotes(
  Ref ref, {
  bool includeArchivedProjects = false,
}) {
  return ref
      .watch(notesRepositoryProvider)
      .watchRecentNotes(includeArchivedProjects: includeArchivedProjects);
}

@riverpod
Stream<List<NoteSummary>> projectNotes(Ref ref, String projectId) {
  return ref.watch(notesRepositoryProvider).watchProjectNotes(projectId);
}

@riverpod
Stream<List<TaskNoteLink>> taskLinks(Ref ref, String taskId) {
  return ref.watch(notesRepositoryProvider).watchTaskLinks(taskId);
}

@riverpod
Stream<NoteDetail?> noteDetail(Ref ref, String noteId) {
  return ref.watch(notesRepositoryProvider).watchNoteDetail(noteId);
}

@riverpod
Stream<List<TaskNoteLink>> noteLinks(Ref ref, String noteId) {
  return ref.watch(notesRepositoryProvider).watchNoteLinks(noteId);
}

@riverpod
Stream<Map<String, int>> allNoteLinkCounts(Ref ref) {
  return ref.watch(notesRepositoryProvider).watchAllNoteLinkCounts();
}

@Riverpod(keepAlive: true)
class NotesController extends _$NotesController {
  @override
  FutureOr<void> build() {}

  Future<NoteDetail?> fetchNoteDetail(String noteId) {
    return ref.read(notesRepositoryProvider).getNoteDetail(noteId);
  }

  Future<void> linkTaskAndNote({
    required String taskId,
    required String noteId,
  }) {
    return ref
        .read(notesRepositoryProvider)
        .linkTaskAndNote(taskId: taskId, noteId: noteId);
  }

  Future<void> unlinkTaskAndNote(String linkId) {
    return ref.read(notesRepositoryProvider).unlinkTaskAndNote(linkId);
  }

  Future<NoteDetail> createNote({
    required String projectId,
    required String title,
    String bodyMarkdown = '',
    NotCardColor? color,
    bool pinned = false,
    bool isContext = false,
  }) {
    return ref
        .read(notesRepositoryProvider)
        .createNote(
          projectId: projectId,
          title: title,
          bodyMarkdown: bodyMarkdown,
          color: color,
          pinned: pinned,
          isContext: isContext,
        );
  }

  Future<({NoteDetail note, TaskNoteLink link})> createNoteFromTask({
    required String taskId,
    required String title,
    String bodyMarkdown = '',
    bool pinned = false,
  }) {
    return ref
        .read(notesRepositoryProvider)
        .createNoteFromTask(
          taskId: taskId,
          title: title,
          bodyMarkdown: bodyMarkdown,
          pinned: pinned,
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
  }) {
    return ref
        .read(notesRepositoryProvider)
        .updateNote(
          noteId: noteId,
          title: title,
          bodyMarkdown: bodyMarkdown,
          color: color,
          clearColor: clearColor,
          pinned: pinned,
          isContext: isContext,
        );
  }

  Future<void> moveNote({
    required String noteId,
    required String targetProjectId,
  }) {
    return ref
        .read(notesRepositoryProvider)
        .moveNote(noteId: noteId, targetProjectId: targetProjectId);
  }

  Future<void> deleteNote(String noteId) {
    return ref.read(notesRepositoryProvider).deleteNote(noteId);
  }
}
