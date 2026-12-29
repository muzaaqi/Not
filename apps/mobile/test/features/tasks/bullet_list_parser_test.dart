import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/tasks/data/bullet_list_parser.dart';

void main() {
  test('parses hyphen bulleted list', () {
    expect(parseBulletedSubtasks('- One\n- Two\n- Three'), [
      'One',
      'Two',
      'Three',
    ]);
  });

  test('parses mixed bullet, checkbox, and numbered list', () {
    expect(parseBulletedSubtasks('* Alpha\n• Beta\n- [ ] Gamma\n1. Delta'), [
      'Alpha',
      'Beta',
      'Gamma',
      'Delta',
    ]);
  });

  test('returns empty for single item or plain multiline paragraph', () {
    expect(parseBulletedSubtasks('- Only one'), isEmpty);
    expect(parseBulletedSubtasks('Line one\nLine two'), isEmpty);
    expect(parseBulletedSubtasks(''), isEmpty);
  });

  test('ignores blank bullets', () {
    expect(parseBulletedSubtasks('- \n- Valid 1\n- Valid 2'), [
      'Valid 1',
      'Valid 2',
    ]);
  });
}
