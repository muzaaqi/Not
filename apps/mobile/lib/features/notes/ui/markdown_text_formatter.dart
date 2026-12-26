import 'package:material_ui/material_ui.dart';

enum DiagramTemplateType { flowchart, er, classDiagram, sequence }

abstract final class MarkdownTextFormatter {
  static TextEditingValue toggleInlineWrap(
    TextEditingValue value,
    String marker,
  ) {
    final text = value.text;
    final start = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final normalizedStart = start <= end ? start : end;
    final normalizedEnd = start <= end ? end : start;

    final selected = text.substring(normalizedStart, normalizedEnd);
    final replacement = '$marker$selected$marker';
    final nextText = text.replaceRange(
      normalizedStart,
      normalizedEnd,
      replacement,
    );

    if (normalizedStart == normalizedEnd) {
      final cursor = normalizedStart + marker.length;
      return value.copyWith(
        text: nextText,
        selection: TextSelection.collapsed(offset: cursor),
      );
    }

    return value.copyWith(
      text: nextText,
      selection: TextSelection(
        baseOffset: normalizedStart + marker.length,
        extentOffset: normalizedEnd + marker.length,
      ),
    );
  }

  static TextEditingValue toggleLinePrefix(
    TextEditingValue value,
    String prefix,
  ) {
    final text = value.text;
    final cursor = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final lineStart = cursor == 0 ? 0 : text.lastIndexOf('\n', cursor - 1) + 1;
    final nextNewline = text.indexOf('\n', cursor);
    final lineEnd = nextNewline == -1 ? text.length : nextNewline;
    final line = text.substring(lineStart, lineEnd);

    if (line.startsWith(prefix)) {
      final nextText = text.replaceRange(
        lineStart,
        lineStart + prefix.length,
        '',
      );
      final nextCursor = (cursor - prefix.length).clamp(
        lineStart,
        nextText.length,
      );
      return value.copyWith(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextCursor),
      );
    }

    final nextText = text.replaceRange(lineStart, lineStart, prefix);
    final nextCursor = (cursor + prefix.length).clamp(0, nextText.length);
    return value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }

  static TextEditingValue insertCodeBlock(TextEditingValue value) {
    return _insertBlock(value, '```\n\n```', cursorOffsetInside: 4);
  }

  static TextEditingValue insertLink(TextEditingValue value) {
    final text = value.text;
    final start = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final normalizedStart = start <= end ? start : end;
    final normalizedEnd = start <= end ? end : start;
    final label = text.substring(normalizedStart, normalizedEnd);
    final display = label.isEmpty ? 'label' : label;
    final replacement = '[$display](https://)';
    final nextText = text.replaceRange(
      normalizedStart,
      normalizedEnd,
      replacement,
    );
    return value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(
        offset: normalizedStart + replacement.length - 1,
      ),
    );
  }

  static TextEditingValue insertTable(TextEditingValue value) {
    const snippet =
        '| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |';
    return _insertBlock(value, snippet);
  }

  static TextEditingValue insertWikiLink(
    TextEditingValue value, {
    String? title,
  }) {
    final text = value.text;
    final start = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final normalizedStart = start <= end ? start : end;
    final normalizedEnd = start <= end ? end : start;
    final selected = text.substring(normalizedStart, normalizedEnd);
    final target = title ?? selected;
    final replacement = '[[$target]]';
    final nextText = text.replaceRange(
      normalizedStart,
      normalizedEnd,
      replacement,
    );
    final cursor = target.isEmpty
        ? normalizedStart + 2
        : normalizedStart + replacement.length;
    return value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }

  static TextEditingValue insertDiagramTemplate(
    TextEditingValue value,
    DiagramTemplateType type,
  ) {
    final template = switch (type) {
      DiagramTemplateType.flowchart =>
        '''
```mermaid
flowchart TD
  A[Start] --> B[Next step]
```''',
      DiagramTemplateType.er =>
        '''
```mermaid
erDiagram
  PROJECT ||--o{ TASK : contains
```''',
      DiagramTemplateType.classDiagram =>
        '''
```mermaid
classDiagram
  class Note {
    +String title
  }
```''',
      DiagramTemplateType.sequence =>
        '''
```mermaid
sequenceDiagram
  participant User
  participant App
  User->>App: Request
  App-->>User: Response
```''',
    };
    return _insertBlock(value, template);
  }

  static TextEditingValue _insertBlock(
    TextEditingValue value,
    String block, {
    int? cursorOffsetInside,
  }) {
    final text = value.text;
    final start = value.selection.start < 0
        ? text.length
        : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final normalizedStart = start <= end ? start : end;
    final normalizedEnd = start <= end ? end : start;

    final prefix = normalizedStart > 0 && text[normalizedStart - 1] != '\n'
        ? '\n\n'
        : (normalizedStart > 0 ? '\n' : '');
    final suffix = normalizedEnd < text.length && text[normalizedEnd] != '\n'
        ? '\n\n'
        : '';
    final replacement = '$prefix$block$suffix';
    final nextText = text.replaceRange(
      normalizedStart,
      normalizedEnd,
      replacement,
    );
    final cursor = cursorOffsetInside != null
        ? normalizedStart + prefix.length + cursorOffsetInside
        : normalizedStart + replacement.length;
    return value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
