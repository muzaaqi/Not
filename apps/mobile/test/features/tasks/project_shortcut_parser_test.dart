import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/projects/data/project_model.dart';
import 'package:not_mobile/features/tasks/data/project_shortcut_parser.dart';

void main() {
  final now = DateTime.utc(2026, 12, 29);
  final general = Project(
    id: 'p-general',
    name: 'General',
    isInbox: true,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
  final notApp = Project(
    id: 'p-not-app',
    name: 'Not App',
    isInbox: false,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
  final archived = Project(
    id: 'p-archived',
    name: 'Archived Proj',
    isInbox: false,
    archivedAt: now,
    createdBy: 'human',
    version: 1,
    createdAt: now,
    updatedAt: now,
  );
  final activeProjects = [general, notApp];

  test('matches multi-word project with hyphen normalization', () {
    final match = parseProjectShortcut('Draft spec #not-app', activeProjects);
    expect(match, isNotNull);
    expect(match!.project.id, 'p-not-app');
    expect(match.cleanedTitle, 'Draft spec');
    expect(match.matchedToken, '#not-app');
  });

  test('matches leading shortcut case-insensitively', () {
    final match = parseProjectShortcut('#General Buy milk', activeProjects);
    expect(match, isNotNull);
    expect(match!.project.id, 'p-general');
    expect(match.cleanedTitle, 'Buy milk');
  });

  test('returns null for unknown tag', () {
    final match = parseProjectShortcut('Fix #unknown bug', activeProjects);
    expect(match, isNull);
  });

  test('ignores archived projects even if passed in list', () {
    final match = parseProjectShortcut('Task #archived-proj', [
      ...activeProjects,
      archived,
    ]);
    expect(match, isNull);
  });

  test('returns empty cleanedTitle when input is only the shortcut', () {
    final match = parseProjectShortcut('Only #not-app', activeProjects);
    expect(match, isNotNull);
    expect(match!.cleanedTitle, 'Only');

    final onlyTag = parseProjectShortcut('#not-app', activeProjects);
    expect(onlyTag, isNotNull);
    expect(onlyTag!.cleanedTitle, '');
  });
}
