import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/strings/app_strings.dart';

void main() {
  test('all AppStrings values are non-empty and follow copy hygiene', () {
    expect(AppStrings.allValues, isNotEmpty);
    for (final value in AppStrings.allValues) {
      expect(value.trim(), isNotEmpty);
      expect(value.contains('—'), isFalse);
      expect(value.contains('&'), isFalse);
    }
  });
}
