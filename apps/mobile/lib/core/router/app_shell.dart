import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/settings/providers/app_update_providers.dart';
import '../../features/settings/ui/app_update_sheet.dart';
import '../../features/tasks/ui/quick_capture_sheet.dart';
import '../notifications/push_providers.dart';
import '../platform/android_intent_bridge.dart';
import '../realtime/realtime_providers.dart';
import '../strings/app_strings.dart';
import '../theme/theme.dart';
import '../widgets/widgets.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    this.onAddPressed,
    this.addSemanticLabel = AppStrings.quickCapture,
  });

  static const double bottomClearance = 104;

  final StatefulNavigationShell navigationShell;
  final VoidCallback? onAddPressed;
  final String addSemanticLabel;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  StreamSubscription<IncomingCaptureIntent>? _intentSubscription;
  late final AppLifecycleListener _lifecycleListener;

  static const List<NotNavDestination> _destinations = [
    NotNavDestination(label: AppStrings.navHome, icon: LucideIcons.house),
    NotNavDestination(
      label: AppStrings.navProjects,
      icon: LucideIcons.folderKanban,
    ),
    NotNavDestination(label: AppStrings.navActive, icon: LucideIcons.listTodo),
    NotNavDestination(
      label: AppStrings.navNotes,
      icon: LucideIcons.notebookPen,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onPause: () {
        if (mounted) {
          ref.read(realtimeControllerProvider.notifier).onAppPaused();
        }
      },
      onResume: () {
        if (mounted) {
          ref.read(realtimeControllerProvider.notifier).onAppResumed();
        }
      },
    );
    final bridge = ref.read(androidIntentBridgeProvider);
    _intentSubscription = bridge.intents.listen(_openIncomingCapture);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(
        bridge.consumePendingIntent().then((intent) {
          if (intent != null && mounted) {
            _openIncomingCapture(intent);
          }
        }),
      );
      unawaited(
        ref
            .read(appUpdateControllerProvider.notifier)
            .checkForUpdates(force: false)
            .then((release) {
              if (release != null && mounted) {
                unawaited(showAppUpdateSheet(context));
              }
            }),
      );
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    unawaited(_intentSubscription?.cancel());
    super.dispose();
  }

  void _openIncomingCapture(IncomingCaptureIntent intent) {
    if (!mounted) {
      return;
    }
    unawaited(
      showQuickCaptureSheet(
        context,
        initialTitle: intent.title,
        initialBody: intent.body,
        initialIsNote: intent.preferNote,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(realtimeControllerProvider);
    ref.watch(pushNotificationControllerProvider);
    return Scaffold(
      extendBody: true,
      backgroundColor: context.colorScheme.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                NotSpacing.lg,
                NotSpacing.sm,
                NotSpacing.lg,
                0,
              ),
              child: NotSyncStatusBanner(),
            ),
            Expanded(child: widget.navigationShell),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NotSpacing.lg,
            NotSpacing.sm,
            NotSpacing.lg,
            NotSpacing.md,
          ),
          child: NotFloatingNav(
            destinations: _destinations,
            selectedIndex: widget.navigationShell.currentIndex,
            onSelect: (index) {
              widget.navigationShell.goBranch(
                index,
                initialLocation: index == widget.navigationShell.currentIndex,
              );
            },
            onAddPressed: widget.onAddPressed ?? () {},
            addSemanticLabel: widget.addSemanticLabel,
          ),
        ),
      ),
    );
  }
}
