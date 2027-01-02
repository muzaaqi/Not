import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/core/settings/code_theme_preset_provider.dart';
import 'package:not_mobile/core/theme/theme.dart';

void main() {
  test(
    'codeThemePresetSettingProvider defaults to appTheme and updates preset',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        container.read(codeThemePresetSettingProvider),
        CodeThemePreset.appTheme,
      );
      container
          .read(codeThemePresetSettingProvider.notifier)
          .setPreset(CodeThemePreset.catppuccinMocha);
      expect(
        container.read(codeThemePresetSettingProvider),
        CodeThemePreset.catppuccinMocha,
      );
    },
  );

  test('NotCodePalette.resolve derives appTheme from app color scheme and provides distinct presets', () {
    final scheme = NotColors.darkColorScheme;
    const notColors = NotColors.dark;

    final appPalette = NotCodePalette.resolve(
      CodeThemePreset.appTheme,
      scheme: scheme,
      notColors: notColors,
    );
    expect(appPalette.background, scheme.surfaceContainerHighest);
    expect(appPalette.keyword, scheme.primary);

    final oneDark = NotCodePalette.resolve(
      CodeThemePreset.oneDark,
      scheme: scheme,
      notColors: notColors,
    );
    expect(oneDark.background, isNot(appPalette.background));
  });
}
