import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'swipe_actions_provider.g.dart';

enum ProjectSwipeAction { pin, archive, delete, none }

enum NoteSwipeAction { pin, move, delete, none }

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

@Riverpod(keepAlive: true)
class ProjectSwipeActions extends _$ProjectSwipeActions {
  @override
  ProjectSwipeConfig build() => const ProjectSwipeConfig();

  void updateConfig(ProjectSwipeConfig config) {
    state = config;
  }
}

@Riverpod(keepAlive: true)
class NoteSwipeActions extends _$NoteSwipeActions {
  @override
  NoteSwipeConfig build() => const NoteSwipeConfig();

  void updateConfig(NoteSwipeConfig config) {
    state = config;
  }
}
