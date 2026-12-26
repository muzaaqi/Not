import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'theme_mode_provider.g.dart';

const String _themeModeKey = 'not_theme_mode';
const FlutterSecureStorage _themeStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: true),
);

ThemeMode _parseThemeMode(String? raw) {
  return switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

@Riverpod(keepAlive: true)
class ThemeModeSetting extends _$ThemeModeSetting {
  @override
  ThemeMode build() {
    unawaited(_restore());
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    try {
      final raw = await _themeStorage.read(key: _themeModeKey);
      if (raw == null || !ref.mounted) {
        return;
      }
      state = _parseThemeMode(raw);
    } on Object {
      return;
    }
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    unawaited(
      _themeStorage
          .write(key: _themeModeKey, value: mode.name)
          .catchError((Object _) {}),
    );
  }
}
