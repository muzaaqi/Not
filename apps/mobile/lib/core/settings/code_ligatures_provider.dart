import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'code_ligatures_provider.g.dart';

const String _codeLigaturesKey = 'code_ligatures_enabled';

const FlutterSecureStorage _storage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: true),
);

@Riverpod(keepAlive: true)
class CodeLigaturesSetting extends _$CodeLigaturesSetting {
  @override
  bool build() {
    unawaited(_restore());
    return true;
  }

  Future<void> _restore() async {
    try {
      final raw = await _storage.read(key: _codeLigaturesKey);
      if (raw == 'false') {
        state = false;
      } else if (raw == 'true') {
        state = true;
      }
    } on Object {
      return;
    }
  }

  void setEnabled(bool enabled) {
    state = enabled;
    unawaited(
      _storage
          .write(key: _codeLigaturesKey, value: enabled ? 'true' : 'false')
          .catchError((Object _) {}),
    );
  }
}
