import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/theme/not_card_color.dart';

part 'note_model.freezed.dart';

@freezed
sealed class NoteSummary with _$NoteSummary {
  const factory NoteSummary({
    required String id,
    required String projectId,
    required String title,
    required String bodyPreview,
    NotCardColor? color,
    DateTime? pinnedAt,
    @Default(false) bool isContext,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(false) bool hasPendingSync,
    @Default(false) bool hasDiagram,
  }) = _NoteSummary;
}

@freezed
sealed class NoteDetail with _$NoteDetail {
  const factory NoteDetail({
    required String id,
    required String projectId,
    required String title,
    required String bodyMarkdown,
    NotCardColor? color,
    DateTime? pinnedAt,
    @Default(false) bool isContext,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(false) bool hasPendingSync,
    @Default(true) bool isBodyLoaded,
  }) = _NoteDetail;
}

@freezed
sealed class TaskNoteLink with _$TaskNoteLink {
  const factory TaskNoteLink({
    required String id,
    required String projectId,
    required String taskId,
    required String noteId,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _TaskNoteLink;
}
