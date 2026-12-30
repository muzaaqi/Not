import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/theme/not_card_color.dart';

part 'project_model.freezed.dart';

@freezed
sealed class Project with _$Project {
  const factory Project({
    required String id,
    required String name,
    String? icon,
    NotCardColor? color,
    required bool isInbox,
    DateTime? pinnedAt,
    DateTime? archivedAt,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(false) bool hasPendingSync,
  }) = _Project;
}
