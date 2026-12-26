import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'token_storage.dart';

part 'storage_providers.g.dart';

@Riverpod(keepAlive: true)
TokenStorage tokenStorage(Ref ref) {
  return SecureTokenStorage(
    const FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: true)),
  );
}
