import 'package:flutter/foundation.dart';

@immutable
class ProjectTaskCounts {
  const ProjectTaskCounts({this.todo = 0, this.doing = 0, this.done = 0});

  final int todo;
  final int doing;
  final int done;

  int get total => todo + doing + done;

  double get progress => total == 0 ? 0 : done / total;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ProjectTaskCounts &&
            other.todo == todo &&
            other.doing == doing &&
            other.done == done);
  }

  @override
  int get hashCode => Object.hash(todo, doing, done);

  @override
  String toString() =>
      'ProjectTaskCounts(todo: $todo, doing: $doing, done: $done)';
}
