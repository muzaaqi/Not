import '../../projects/data/project_model.dart';

class ProjectShortcutMatch {
  const ProjectShortcutMatch({
    required this.project,
    required this.cleanedTitle,
    required this.matchedToken,
  });

  final Project project;
  final String cleanedTitle;
  final String matchedToken;
}

final RegExp _shortcutTokenPattern = RegExp(r'(?:^|\s)(#([a-zA-Z0-9_-]+))');

String _normalizeProjectSlug(String name) {
  return name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');
}

ProjectShortcutMatch? parseProjectShortcut(
  String input,
  List<Project> activeProjects,
) {
  final eligibleProjects = activeProjects
      .where((project) => project.archivedAt == null)
      .toList(growable: false);
  if (eligibleProjects.isEmpty || input.isEmpty) {
    return null;
  }

  final bySlug = <String, Project>{
    for (final project in eligibleProjects)
      _normalizeProjectSlug(project.name): project,
  };

  final matches = _shortcutTokenPattern.allMatches(input).toList();
  for (var index = matches.length - 1; index >= 0; index--) {
    final match = matches[index];
    final token = match.group(1)!;
    final rawSlug = match.group(2)!.toLowerCase();
    final matchedProject = bySlug[rawSlug];
    if (matchedProject == null) {
      continue;
    }

    final tokenStart = input.indexOf(token, match.start);
    final before = input.substring(0, tokenStart);
    final after = input.substring(tokenStart + token.length);
    final cleanedTitle = '$before $after'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return ProjectShortcutMatch(
      project: matchedProject,
      cleanedTitle: cleanedTitle,
      matchedToken: token,
    );
  }

  return null;
}
