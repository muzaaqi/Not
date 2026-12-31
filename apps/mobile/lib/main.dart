import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/settings/theme_mode_provider.dart';
import 'core/strings/app_strings.dart';
import 'core/sync/connectivity_provider.dart';
import 'core/sync/sync_providers.dart';
import 'core/theme/theme.dart';
import 'features/auth/data/auth_models.dart';
import 'features/auth/providers/auth_controller.dart';
import 'features/projects/providers/projects_providers.dart';

Future<void> _initializeFirebaseSafely() async {
  try {
    await Firebase.initializeApp();
  } on Object {
    return;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeFirebaseSafely();
  runApp(const ProviderScope(child: MainApp()));
}

class MainApp extends ConsumerStatefulWidget {
  const MainApp({super.key});

  @override
  ConsumerState<MainApp> createState() => _MainAppState();
}

class _MainAppState extends ConsumerState<MainApp> {
  bool? _lastOnline;
  final Set<String> _seededUserIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _maybeSeedSampleProject(ref.read(authControllerProvider).value);
    });
  }

  void _maybeSeedSampleProject(AuthState? authState) {
    if (authState is! AuthenticatedState || authState.isOfflineSession) {
      return;
    }
    final userId = authState.user.id;
    if (userId.isEmpty ||
        userId == 'offline' ||
        _seededUserIds.contains(userId)) {
      return;
    }
    _seededUserIds.add(userId);
    unawaited(_syncThenSeed(userId));
  }

  Future<void> _syncThenSeed(String userId) async {
    try {
      final engine = ref.read(syncEngineProvider);
      await engine.syncNow();
      if (!mounted) {
        return;
      }
      final currentAuth = ref.read(authControllerProvider).value;
      if (currentAuth is! AuthenticatedState ||
          currentAuth.isOfflineSession ||
          currentAuth.user.id != userId) {
        return;
      }
      final status = engine.currentStatus;
      final syncSucceeded =
          status.isOnline &&
          status.lastError == null &&
          status.lastSyncedAt != null;
      if (!syncSucceeded) {
        _seededUserIds.remove(userId);
        return;
      }
      await ref
          .read(sampleProjectSeederProvider)
          .seedIfFirstRun(userId: userId);
    } on Object {
      _seededUserIds.remove(userId);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<bool>>(connectivityStatusProvider, (previous, next) {
      if (!next.hasValue) {
        return;
      }
      final isNowOnline = next.requireValue;
      final wasOffline = _lastOnline == false;
      _lastOnline = isNowOnline;
      final isAuthenticated =
          ref.read(authControllerProvider).value is AuthenticatedState;

      if (wasOffline && isNowOnline && isAuthenticated) {
        ref.read(syncEngineProvider).syncNow();
      }
    });

    ref.listen<AsyncValue<AuthState>>(authControllerProvider, (previous, next) {
      final authState = next.value;
      if (authState is! AuthenticatedState) {
        _seededUserIds.clear();
        return;
      }
      _maybeSeedSampleProject(authState);
    });

    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeSettingProvider);

    return MaterialApp.router(
      title: AppStrings.appName,
      theme: NotTheme.light(),
      darkTheme: NotTheme.dark(),
      themeMode: themeMode,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
