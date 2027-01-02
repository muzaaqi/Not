final RegExp _fencePattern = RegExp(r'^\s*(```|~~~)');
final RegExp _checklistPattern = RegExp(r'^(\s*[-*+]\s+\[)([ xX])(\])');

String toggleMarkdownChecklistAt(String markdown, int checkboxIndex) {
  if (checkboxIndex < 0 || markdown.isEmpty) {
    return markdown;
  }
  final lines = markdown.split('\n');
  var inFence = false;
  var currentIndex = 0;

  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    final line = lines[lineIndex];
    if (_fencePattern.hasMatch(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) {
      continue;
    }
    final match = _checklistPattern.firstMatch(line);
    if (match == null) {
      continue;
    }
    if (currentIndex == checkboxIndex) {
      final isChecked = match.group(2)!.toLowerCase() == 'x';
      final replacement =
          '${match.group(1)}${isChecked ? ' ' : 'x'}${match.group(3)}';
      lines[lineIndex] = line.replaceFirst(_checklistPattern, replacement);
      return lines.join('\n');
    }
    currentIndex += 1;
  }

  return markdown;
}
