import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/tasks/data/task_markdown_formatter.dart';
import 'package:not_mobile/features/tasks/data/task_model.dart';

void main() {
  final now = DateTime.utc(2026, 12, 29);

  Task makeTask({
    required String id,
    required String title,
    TaskStatus status = TaskStatus.todo,
    String description = '',
    String? parentId,
  }) {
    return Task(
      id: id,
      projectId: 'p-1',
      parentId: parentId,
      title: title,
      status: status,
      description: description,
      position: 1024,
      createdBy: 'human',
      version: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('formats doing task with description and subtasks', () {
    final task = makeTask(
      id: 't-1',
      title: 'Build Home Hub',
      status: TaskStatus.doing,
      description: 'Combine search and summary',
    );
    final subtasks = [
      makeTask(
        id: 's-1',
        parentId: 't-1',
        title: 'Add bento tiles',
        status: TaskStatus.done,
      ),
      makeTask(
        id: 's-2',
        parentId: 't-1',
        title: 'Wire tests',
        status: TaskStatus.todo,
      ),
    ];

    expect(
      formatTaskAsMarkdown(
        task: task,
        subtasks: subtasks,
        projectName: 'Not App',
      ),
      '- [ ] Build Home Hub *(Doing · Not App)*\n'
      '\n'
      '  Combine search and summary\n'
      '\n'
      '  - [x] Add bento tiles\n'
      '  - [ ] Wire tests',
    );
  });

  test('formats completed task without description or subtasks', () {
    final task = makeTask(id: 't-2', title: 'Ship PR', status: TaskStatus.done);

    expect(
      formatTaskAsMarkdown(task: task, subtasks: const []),
      '- [x] Ship PR *(Done)*',
    );
  });
}
