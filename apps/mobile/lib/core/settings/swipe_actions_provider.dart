import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'swipe_actions_provider.g.dart';

enum ProjectSwipeAction { pin, archive, delete, none }

enum NoteSwipeAction { pin, move, delete, none }

const String _projectRightKey = 'swipe_project_right';
const String _projectLeftKey = 'swipe_project_left';
const String _noteRightKey = 'swipe_note_right';
const String _noteLeftKey = 'swipe_note_left';

const FlutterSecureStorage _storage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: true),
);

@immutable
class ProjectSwipeConfig {
  const ProjectSwipeConfig({
    this.swipeRight = ProjectSwipeAction.pin,
    this.swipeLeft = ProjectSwipeAction.archive,
  });

  final ProjectSwipeAction swipeRight;
  final ProjectSwipeAction swipeLeft;

  ProjectSwipeConfig copyWith({
    ProjectSwipeAction? swipeRight,
    ProjectSwipeAction? swipeLeft,
  }) {
    return ProjectSwipeConfig(
      swipeRight: swipeRight ?? this.swipeRight,
      swipeLeft: swipeLeft ?? this.swipeLeft,
    );
  }
}

@immutable
class NoteSwipeConfig {
  const NoteSwipeConfig({
    this.swipeRight = NoteSwipeAction.pin,
    this.swipeLeft = NoteSwipeAction.delete,
  });

  final NoteSwipeAction swipeRight;
  final NoteSwipeAction swipeLeft;

  NoteSwipeConfig copyWith({
    NoteSwipeAction? swipeRight,
    NoteSwipeAction? swipeLeft,
  }) {
    return NoteSwipeConfig(
      swipeRight: swipeRight ?? this.swipeRight,
      swipeLeft: swipeLeft ?? this.swipeLeft,
    );
  }
}

ProjectSwipeAction _parseProjectAction(
  String? raw,
  ProjectSwipeAction fallback,
) {
  for (final action in ProjectSwipeAction.values) {
    if (action.name == raw) {
      return action;
    }
  }
  return fallback;
}

NoteSwipeAction _parseNoteAction(String? raw, NoteSwipeAction fallback) {
  for (final action in NoteSwipeAction.values) {
    if (action.name == raw) {
      return action;
    }
  }
  return fallback;
}

@Riverpod(keepAlive: true)
class ProjectSwipeActions extends _$ProjectSwipeActions {
  @override
  ProjectSwipeConfig build() {
    unawaited(_restore());
    return const ProjectSwipeConfig();
  }

  Future<void> _restore() async {
    try {
      final right = await _storage.read(key: _projectRightKey);
      final left = await _storage.read(key: _projectLeftKey);
      if (right == null && left == null) {
        return;
      }
      state = ProjectSwipeConfig(
        swipeRight: _parseProjectAction(right, ProjectSwipeAction.pin),
        swipeLeft: _parseProjectAction(left, ProjectSwipeAction.archive),
      );
    } on Object {
      return;
    }
  }

  void updateConfig(ProjectSwipeConfig config) {
    state = config;
    unawaited(_persist(config).catchError((Object _) {}));
  }

  Future<void> _persist(ProjectSwipeConfig config) async {
    await _storage.write(key: _projectRightKey, value: config.swipeRight.name);
    await _storage.write(key: _projectLeftKey, value: config.swipeLeft.name);
  }
}

@Riverpod(keepAlive: true)
class NoteSwipeActions extends _$NoteSwipeActions {
  @override
  NoteSwipeConfig build() {
    unawaited(_restore());
    return const NoteSwipeConfig();
  }

  Future<void> _restore() async {
    try {
      final right = await _storage.read(key: _noteRightKey);
      final left = await _storage.read(key: _noteLeftKey);
      if (right == null && left == null) {
        return;
      }
      state = NoteSwipeConfig(
        swipeRight: _parseNoteAction(right, NoteSwipeAction.pin),
        swipeLeft: _parseNoteAction(left, NoteSwipeAction.delete),
      );
    } on Object {
      return;
    }
  }

  void updateConfig(NoteSwipeConfig config) {
    state = config;
    unawaited(_persist(config).catchError((Object _) {}));
  }

  Future<void> _persist(NoteSwipeConfig config) async {
    await _storage.write(key: _noteRightKey, value: config.swipeRight.name);
    await _storage.write(key: _noteLeftKey, value: config.swipeLeft.name);
  }
}
