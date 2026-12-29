final RegExp _bulletLinePattern = RegExp(
  r'^\s*(?:[-*•]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)(.+)$',
);

List<String> parseBulletedSubtasks(String raw) {
  if (raw.trim().isEmpty) {
    return const <String>[];
  }

  final items = <String>[];
  for (final line in raw.split(RegExp(r'\r?\n'))) {
    final match = _bulletLinePattern.firstMatch(line);
    if (match == null) {
      continue;
    }
    final text = match.group(1)?.trim() ?? '';
    if (text.isNotEmpty) {
      items.add(text);
    }
  }

  return items.length >= 2 ? items : const <String>[];
}
