import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_error.dart';

@immutable
class NoteRevisionSummary {
  const NoteRevisionSummary({
    required this.id,
    required this.noteId,
    required this.revisionNumber,
    required this.title,
    required this.bodyPreview,
    required this.createdBy,
    required this.createdAt,
    this.createdByLabel,
  });

  final String id;
  final String noteId;
  final int revisionNumber;
  final String title;
  final String bodyPreview;
  final String createdBy;
  final String? createdByLabel;
  final DateTime createdAt;
}

class NoteRevisionsRepository {
  NoteRevisionsRepository({required this.dio});

  final Dio dio;

  Future<List<NoteRevisionSummary>> list(String noteId) async {
    try {
      final response = await dio.get<Map<Object?, Object?>>(
        '/notes/$noteId/revisions',
      );
      final rawItems = response.data?['items'];
      if (rawItems is! List<Object?>) {
        return const <NoteRevisionSummary>[];
      }
      final items = <NoteRevisionSummary>[];
      for (final rawItem in rawItems) {
        if (rawItem is! Map<Object?, Object?>) continue;
        final id = rawItem['id'];
        final revisionNoteId = rawItem['note_id'];
        final revisionNumber = rawItem['revision_number'];
        final title = rawItem['title'];
        final bodyPreview = rawItem['body_preview'];
        final createdBy = rawItem['created_by'];
        final createdAtRaw = rawItem['created_at'];
        if (id is! String ||
            revisionNoteId is! String ||
            revisionNumber is! int ||
            title is! String) {
          continue;
        }
        items.add(
          NoteRevisionSummary(
            id: id,
            noteId: revisionNoteId,
            revisionNumber: revisionNumber,
            title: title,
            bodyPreview: bodyPreview as String? ?? '',
            createdBy: createdBy as String? ?? 'human',
            createdByLabel: rawItem['created_by_label'] as String?,
            createdAt:
                DateTime.tryParse(createdAtRaw as String? ?? '')?.toUtc() ??
                DateTime.now().toUtc(),
          ),
        );
      }
      return items;
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }

  Future<void> restore({
    required String noteId,
    required String revisionId,
    required int expectedVersion,
  }) async {
    try {
      await dio.post<Map<Object?, Object?>>(
        '/notes/$noteId/revisions/$revisionId/restore',
        data: {'expected_version': expectedVersion},
      );
    } on DioException catch (error) {
      throw ApiError.fromDioException(error);
    }
  }
}
