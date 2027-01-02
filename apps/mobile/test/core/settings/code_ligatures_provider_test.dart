import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:not_mobile/core/settings/code_ligatures_provider.dart';
import 'package:not_mobile/core/theme/not_typography.dart';

void main() {
  test('codeLigaturesSettingProvider defaults to true and updates state', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(codeLigaturesSettingProvider), isTrue);
    container.read(codeLigaturesSettingProvider.notifier).setEnabled(false);
    expect(container.read(codeLigaturesSettingProvider), isFalse);
  });

  test(
    'NotTypography.monoStyle uses JetBrainsMono and toggles ligature features',
    () {
      const base = TextStyle(fontSize: 13);

      final enabled = NotTypography.monoStyle(base, enableLigatures: true);
      expect(enabled.fontFamily, 'JetBrainsMono');
      expect(enabled.fontFeatures, contains(const FontFeature.enable('liga')));
      expect(enabled.fontFeatures, contains(const FontFeature.enable('calt')));

      final disabled = NotTypography.monoStyle(base, enableLigatures: false);
      expect(disabled.fontFamily, 'JetBrainsMono');
      expect(
        disabled.fontFeatures,
        contains(const FontFeature.disable('liga')),
      );
      expect(
        disabled.fontFeatures,
        contains(const FontFeature.disable('calt')),
      );
    },
  );
}
