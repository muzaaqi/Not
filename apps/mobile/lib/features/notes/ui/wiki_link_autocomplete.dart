import 'package:material_ui/material_ui.dart';

class WikiLinkTrigger {
  const WikiLinkTrigger({
    required this.startOffset,
    required this.cursorOffset,
    required this.query,
  });

  final int startOffset;
  final int cursorOffset;
  final String query;
}

WikiLinkTrigger? detectWikiLinkTrigger(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid || !selection.isCollapsed) {
    return null;
  }
  final cursor = selection.baseOffset;
  if (cursor < 2 || cursor > value.text.length) {
    return null;
  }
  final beforeCursor = value.text.substring(0, cursor);
  final openIndex = beforeCursor.lastIndexOf('[[');
  if (openIndex == -1) {
    return null;
  }
  final query = beforeCursor.substring(openIndex + 2);
  if (query.contains(']]') || query.contains('\n')) {
    return null;
  }
  return WikiLinkTrigger(
    startOffset: openIndex,
    cursorOffset: cursor,
    query: query,
  );
}

TextEditingValue applyWikiLinkCompletion(
  TextEditingValue value,
  WikiLinkTrigger trigger,
  String noteTitle,
) {
  final replacement = '[[${noteTitle.trim()}]]';
  final newText = value.text.replaceRange(
    trigger.startOffset,
    trigger.cursorOffset,
    replacement,
  );
  final nextCursor = trigger.startOffset + replacement.length;
  return TextEditingValue(
    text: newText,
    selection: TextSelection.collapsed(offset: nextCursor),
  );
}
