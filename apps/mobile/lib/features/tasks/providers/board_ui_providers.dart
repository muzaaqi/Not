import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/task_model.dart';

part 'board_ui_providers.g.dart';

@immutable
class AddTaskDraft {
  const AddTaskDraft({
    this.title = '',
    this.description = '',
    this.status = TaskStatus.todo,
    this.subtasks = const <String>[],
  });

  final String title;
  final String description;
  final TaskStatus status;
  final List<String> subtasks;

  bool get hasContent =>
      title.trim().isNotEmpty ||
      description.trim().isNotEmpty ||
      subtasks.isNotEmpty;

  AddTaskDraft copyWith({
    String? title,
    String? description,
    TaskStatus? status,
    List<String>? subtasks,
  }) {
    return AddTaskDraft(
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      subtasks: subtasks ?? this.subtasks,
    );
  }
}

enum ProjectSection { board, notes }

@Riverpod(keepAlive: true)
class ActiveProjectSection extends _$ActiveProjectSection {
  @override
  ProjectSection build() => ProjectSection.board;

  void setSection(ProjectSection section) {
    state = section;
  }
}

@Riverpod(keepAlive: true)
class ActiveBoardStatus extends _$ActiveBoardStatus {
  @override
  TaskStatus build() => TaskStatus.todo;

  void setStatus(TaskStatus status) {
    state = status;
  }
}

@Riverpod(keepAlive: true)
class AddTaskDrafts extends _$AddTaskDrafts {
  @override
  Map<String, AddTaskDraft> build() => const <String, AddTaskDraft>{};

  void saveDraft(String projectId, AddTaskDraft draft) {
    final next = Map<String, AddTaskDraft>.from(state);
    if (!draft.hasContent) {
      next.remove(projectId);
    } else {
      next[projectId] = draft;
    }
    state = next;
  }

  void clearDraft(String projectId) {
    if (!state.containsKey(projectId)) {
      return;
    }
    final next = Map<String, AddTaskDraft>.from(state);
    next.remove(projectId);
    state = next;
  }
}
