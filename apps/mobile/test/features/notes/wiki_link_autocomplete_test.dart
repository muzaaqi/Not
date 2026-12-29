import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/features/notes/ui/wiki_link_autocomplete.dart';

void main() {
  test('detects open [[wiki link query at cursor', () {
    const value = TextEditingValue(
      text: 'See [[api',
      selection: TextSelection.collapsed(offset: 9),
    );
    final trigger = detectWikiLinkTrigger(value);
    expect(trigger, isNotNull);
    expect(trigger!.startOffset, 4);
    expect(trigger.cursorOffset, 9);
    expect(trigger.query, 'api');
  });

  test('returns null when link is closed or spans newline', () {
    const closed = TextEditingValue(
      text: 'See [[api]] ok',
      selection: TextSelection.collapsed(offset: 14),
    );
    expect(detectWikiLinkTrigger(closed), isNull);

    const multiline = TextEditingValue(
      text: 'See [[\napi',
      selection: TextSelection.collapsed(offset: 10),
    );
    expect(detectWikiLinkTrigger(multiline), isNull);
  });

  test(
    'applies wiki link completion and moves cursor past closing brackets',
    () {
      const value = TextEditingValue(
        text: 'See [[api next',
        selection: TextSelection.collapsed(offset: 9),
      );
      final trigger = detectWikiLinkTrigger(value)!;
      final next = applyWikiLinkCompletion(value, trigger, 'API Spec');
      expect(next.text, 'See [[API Spec]] next');
      expect(next.selection.baseOffset, 16);
    },
  );
}
