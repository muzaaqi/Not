import 'package:flutter_test/flutter_test.dart';
import 'package:not_mobile/features/settings/data/oauth_connections_repository.dart';

void main() {
  test('OAuthConnection displayName falls back to clientId when name is blank', () {
    const named = OAuthConnection(
      clientId: 'client-1',
      clientName: 'Claude',
      redirectHost: 'claude.ai',
      scopes: ['not:read', 'not:write'],
      createdAt: null,
    );
    const unnamed = OAuthConnection(
      clientId: 'client-2',
      clientName: '   ',
      redirectHost: 'gemini.google.com',
      scopes: ['not:read'],
      createdAt: null,
    );

    expect(named.displayName, 'Claude');
    expect(named.canWrite, isTrue);
    expect(unnamed.displayName, 'client-2');
    expect(unnamed.canWrite, isFalse);
  });
}
