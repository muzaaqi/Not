import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../notes/data/notes_repository.dart';
import '../../tasks/data/task_model.dart';
import '../../tasks/data/tasks_repository.dart';
import 'projects_repository.dart';

class SampleProjectSeeder {
  SampleProjectSeeder({
    required this.projectsRepository,
    required this.tasksRepository,
    required this.notesRepository,
    FlutterSecureStorage? secureStorage,
  }) : _secureStorage =
           secureStorage ??
           const FlutterSecureStorage(
             aOptions: AndroidOptions(resetOnError: true),
           );

  static const String sampleProjectName = 'Getting Started';
  static const String _seededKeyPrefix = 'not_sample_seeded_';

  final ProjectsRepository projectsRepository;
  final TasksRepository tasksRepository;
  final NotesRepository notesRepository;
  final FlutterSecureStorage _secureStorage;

  Future<bool> seedIfFirstRun({required String userId}) async {
    final trimmedUserId = userId.trim();
    if (trimmedUserId.isEmpty || trimmedUserId == 'offline') {
      return false;
    }

    final storageKey = '$_seededKeyPrefix$trimmedUserId';
    String? alreadySeeded;
    try {
      alreadySeeded = await _secureStorage.read(key: storageKey);
    } on Object {
      return false;
    }
    if (alreadySeeded != null) {
      return false;
    }

    final existingProjects = await projectsRepository
        .watchProjects(includeArchived: true)
        .first;
    final hasCustomProject = existingProjects.any(
      (project) => !project.isInbox,
    );
    if (hasCustomProject) {
      await _markSeeded(storageKey);
      return false;
    }

    final project = await projectsRepository.createProject(
      name: sampleProjectName,
      triggerSync: false,
    );
    final firstTask = await tasksRepository.createTask(
      projectId: project.id,
      title: 'Explore your first project board',
      description:
          'Swipe right on a card to move it forward, or drag to reorder tasks.',
      status: TaskStatus.todo,
      triggerSync: false,
    );
    await tasksRepository.createTask(
      projectId: project.id,
      parentId: firstTask.id,
      title: 'Open the linked overview note',
      status: TaskStatus.todo,
      triggerSync: false,
    );
    await tasksRepository.createTask(
      projectId: project.id,
      parentId: firstTask.id,
      title: 'Try creating an Agent API key in Settings',
      status: TaskStatus.todo,
      triggerSync: false,
    );
    await tasksRepository.createTask(
      projectId: project.id,
      title: 'Write a quick Markdown note',
      description: 'Switch between Read, Live Edit, and Source modes from the editor bar.',
      status: TaskStatus.doing,
      triggerSync: false,
    );
    await tasksRepository.createTask(
      projectId: project.id,
      title: 'Sign in with Google',
      description: 'Your tasks and notes sync across devices automatically.',
      status: TaskStatus.done,
      triggerSync: false,
    );

    await notesRepository.createNoteFromTask(
      taskId: firstTask.id,
      title: 'Project workflow overview',
      bodyMarkdown: '''
# Project workflow overview

Use this project to try tasks, subtasks, Markdown notes, and Mermaid diagrams.

## How work flows

```mermaid
flowchart LR
  Todo[Todo] --> Doing[Doing]
  Doing --> Done[Done]
  Todo -.-> Note[Linked Note]
```

## Quick tips

- Tap any task card to edit details, add subtasks, or link notes.
- Connect an AI agent through Settings using a scoped MCP API key.
- Link notes inside the same project with [[Project workflow overview]].
''',
      triggerSync: false,
    );

    await _markSeeded(storageKey);
    unawaited(projectsRepository.syncEngine.syncNow());
    return true;
  }

  Future<void> _markSeeded(String storageKey) async {
    for (var attempt = 0; attempt < 2; attempt += 1) {
      try {
        await _secureStorage.write(key: storageKey, value: 'true');
        return;
      } on Object {
        if (attempt == 1) {
          return;
        }
      }
    }
  }
}
