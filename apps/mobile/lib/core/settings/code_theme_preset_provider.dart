import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../theme/not_code_theme.dart';

part 'code_theme_preset_provider.g.dart';

const String _codeThemePresetKey = 'code_theme_preset';

const FlutterSecureStorage _storage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: true),
);

CodeThemePreset _parsePreset(String? raw) {
  for (final preset in CodeThemePreset.values) {
    if (preset.name == raw) {
      return preset;
    }
  }
  return CodeThemePreset.appTheme;
}

@Riverpod(keepAlive: true)
class CodeThemePresetSetting extends _$CodeThemePresetSetting {
  @override
  CodeThemePreset build() {
    unawaited(_restore());
    return CodeThemePreset.appTheme;
  }

  Future<void> _restore() async {
    try {
      final raw = await _storage.read(key: _codeThemePresetKey);
      if (raw == null) {
        return;
      }
      state = _parsePreset(raw);
    } on Object {
      return;
    }
  }

  void setPreset(CodeThemePreset preset) {
    state = preset;
    unawaited(
      _storage
          .write(key: _codeThemePresetKey, value: preset.name)
          .catchError((Object _) {}),
    );
  }
}
