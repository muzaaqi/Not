class MarkdownHeading {
  const MarkdownHeading({
    required this.level,
    required this.text,
    required this.lineIndex,
    required this.relativeOffset,
  });

  final int level;
  final String text;
  final int lineIndex;
  final double relativeOffset;
}

final RegExp _headingPattern = RegExp(r'^(#{1,6})\s+(.+?)\s*#*\s*$');
final RegExp _fencePattern = RegExp(r'^\s*(```|~~~)');

List<MarkdownHeading> parseMarkdownHeadings(String markdown) {
  if (markdown.trim().isEmpty) {
    return const <MarkdownHeading>[];
  }
  final lines = markdown.split(RegExp(r'\r?\n'));
  final totalLines = lines.length;
  final headings = <MarkdownHeading>[];
  var inFence = false;

  for (var index = 0; index < totalLines; index++) {
    final line = lines[index];
    if (_fencePattern.hasMatch(line)) {
      inFence = !inFence;
      continue;
    }
    if (inFence) {
      continue;
    }
    final match = _headingPattern.firstMatch(line);
    if (match == null) {
      continue;
    }
    final level = match.group(1)!.length;
    final text = match.group(2)!.trim();
    if (text.isEmpty) {
      continue;
    }
    final relativeOffset = totalLines <= 1 ? 0.0 : index / (totalLines - 1);
    headings.add(
      MarkdownHeading(
        level: level,
        text: text,
        lineIndex: index,
        relativeOffset: relativeOffset.clamp(0.0, 1.0),
      ),
    );
  }

  return headings;
}

String slugifyMarkdownHeading(String title) {
  final lower = title.trim().toLowerCase();
  final stripped = lower.replaceAll(RegExp(r'[^a-z0-9\s-]'), '');
  final collapsed = stripped.replaceAll(RegExp(r'[\s-]+'), '-');
  return collapsed.replaceAll(RegExp(r'^-+|-+$'), '');
}
