import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/notes/data/note_templates.dart';

void main() {
  test('blank template is empty string', () {
    expect(buildNoteTemplateMarkdown(NoteTemplateKind.blank), '');
  });

  test('structured templates contain headings and no em dashes', () {
    for (final kind in [
      NoteTemplateKind.lecture,
      NoteTemplateKind.technicalDecision,
      NoteTemplateKind.meeting,
    ]) {
      final markdown = buildNoteTemplateMarkdown(kind);
      expect(markdown.trim(), isNotEmpty);
      expect(markdown.contains('## '), isTrue);
      expect(markdown.contains('—'), isFalse);
    }
  });
}
