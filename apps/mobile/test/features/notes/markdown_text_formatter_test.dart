import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/features/notes/ui/markdown_text_formatter.dart';

void main() {
  test(
    'toggleInlineWrap wraps selected text and places cursor inside markers when collapsed',
    () {
      final wrapped = MarkdownTextFormatter.toggleInlineWrap(
        const TextEditingValue(
          text: 'hello world',
          selection: TextSelection(baseOffset: 6, extentOffset: 11),
        ),
        '**',
      );
      expect(wrapped.text, 'hello **world**');

      final collapsed = MarkdownTextFormatter.toggleInlineWrap(
        const TextEditingValue(
          text: 'hello ',
          selection: TextSelection.collapsed(offset: 6),
        ),
        '*',
      );
      expect(collapsed.text, 'hello **');
      expect(collapsed.selection.baseOffset, 7);
    },
  );

  test(
    'toggleLinePrefix prefixes current line and removes prefix when already present',
    () {
      final added = MarkdownTextFormatter.toggleLinePrefix(
        const TextEditingValue(
          text: 'First line\nSecond line',
          selection: TextSelection.collapsed(offset: 15),
        ),
        '- [ ] ',
      );
      expect(added.text, 'First line\n- [ ] Second line');

      final removed = MarkdownTextFormatter.toggleLinePrefix(
        TextEditingValue(
          text: added.text,
          selection: const TextSelection.collapsed(offset: 20),
        ),
        '- [ ] ',
      );
      expect(removed.text, 'First line\nSecond line');
    },
  );

  test(
    'insertCodeBlock, insertLink, insertTable, and insertWikiLink produce valid GFM syntax',
    () {
      const empty = TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      expect(
        MarkdownTextFormatter.insertCodeBlock(empty).text,
        contains('```\n\n```'),
      );
      expect(
        MarkdownTextFormatter.insertLink(
          const TextEditingValue(
            text: 'Docs',
            selection: TextSelection(baseOffset: 0, extentOffset: 4),
          ),
        ).text,
        '[Docs](https://)',
      );
      expect(
        MarkdownTextFormatter.insertTable(empty).text,
        contains('| Column 1 | Column 2 |'),
      );
      expect(
        MarkdownTextFormatter.insertWikiLink(
          const TextEditingValue(
            text: 'Spec',
            selection: TextSelection(baseOffset: 0, extentOffset: 4),
          ),
        ).text,
        '[[Spec]]',
      );
    },
  );

  test(
    'insertDiagramTemplate inserts valid fenced mermaid skeletons for all 4 types',
    () {
      const empty = TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      expect(
        MarkdownTextFormatter.insertDiagramTemplate(
          empty,
          DiagramTemplateType.flowchart,
        ).text,
        contains('```mermaid\nflowchart TD'),
      );
      expect(
        MarkdownTextFormatter.insertDiagramTemplate(
          empty,
          DiagramTemplateType.er,
        ).text,
        contains('```mermaid\nerDiagram'),
      );
      expect(
        MarkdownTextFormatter.insertDiagramTemplate(
          empty,
          DiagramTemplateType.classDiagram,
        ).text,
        contains('```mermaid\nclassDiagram'),
      );
      expect(
        MarkdownTextFormatter.insertDiagramTemplate(
          empty,
          DiagramTemplateType.sequence,
        ).text,
        contains('```mermaid\nsequenceDiagram'),
      );
    },
  );
}
