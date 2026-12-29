import 'task_model.dart';

String _statusLabel(TaskStatus status) {
  return switch (status) {
    TaskStatus.todo => 'Todo',
    TaskStatus.doing => 'Doing',
    TaskStatus.done => 'Done',
  };
}

String formatTaskAsMarkdown({
  required Task task,
  required List<Task> subtasks,
  String? projectName,
}) {
  final checkbox = task.status == TaskStatus.done ? 'x' : ' ';
  final status = _statusLabel(task.status);
  final trimmedProject = projectName?.trim() ?? '';
  final meta = trimmedProject.isEmpty ? status : '$status · $trimmedProject';

  final buffer = StringBuffer('- [$checkbox] ${task.title.trim()} *($meta)*');
  final description = task.description.trim();
  if (description.isNotEmpty) {
    final indentedDescription = description
        .split('\n')
        .map((line) => line.isEmpty ? '' : '  $line')
        .join('\n');
    buffer
      ..write('\n\n')
      ..write(indentedDescription);
  }

  if (subtasks.isNotEmpty) {
    buffer.write('\n');
    for (final subtask in subtasks) {
      final subCheck = subtask.status == TaskStatus.done ? 'x' : ' ';
      buffer.write('\n  - [$subCheck] ${subtask.title.trim()}');
    }
  }

  return buffer.toString();
}
