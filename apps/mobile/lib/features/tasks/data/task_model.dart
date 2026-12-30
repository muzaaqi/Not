import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/theme/not_card_color.dart';

part 'task_model.freezed.dart';

enum TaskStatus {
  todo,
  doing,
  done;

  static TaskStatus fromWire(String raw) {
    return switch (raw) {
      'todo' => TaskStatus.todo,
      'doing' => TaskStatus.doing,
      'done' => TaskStatus.done,
      _ => TaskStatus.todo,
    };
  }

  TaskStatus next() {
    return switch (this) {
      TaskStatus.todo => TaskStatus.doing,
      TaskStatus.doing => TaskStatus.done,
      TaskStatus.done => TaskStatus.done,
    };
  }

  TaskStatus previous() {
    return switch (this) {
      TaskStatus.todo => TaskStatus.todo,
      TaskStatus.doing => TaskStatus.todo,
      TaskStatus.done => TaskStatus.doing,
    };
  }
}

@freezed
sealed class Task with _$Task {
  const factory Task({
    required String id,
    required String projectId,
    String? parentId,
    required String title,
    required TaskStatus status,
    required String description,
    NotCardColor? color,
    required int position,
    required String createdBy,
    String? createdByLabel,
    required int version,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(false) bool hasPendingSync,
  }) = _Task;
}

@freezed
sealed class ActiveTask with _$ActiveTask {
  const factory ActiveTask({
    required Task task,
    required String projectName,
    String? projectIcon,
  }) = _ActiveTask;
}
