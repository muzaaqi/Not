import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_error.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../providers/auth_controller.dart';

class WelcomeSignInScreen extends ConsumerStatefulWidget {
  const WelcomeSignInScreen({super.key});

  @override
  ConsumerState<WelcomeSignInScreen> createState() =>
      _WelcomeSignInScreenState();
}

class _WelcomeSignInScreenState extends ConsumerState<WelcomeSignInScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.88);
  int _activeIndex = 0;

  static const int _slideCount = 3;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToSlide(int index) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _pageController.jumpToPage(index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: NotDuration.normal,
      curve: Curves.easeOut,
    );
  }

  String _mapAuthError(Object error) {
    if (error is ApiError) {
      return error.message;
    }
    if (error is StateError && error.message == AppStrings.signInCancelled) {
      return AppStrings.signInCancelled;
    }
    return AppStrings.signInFailed;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isLoading;
    final errorMessage = authState.hasError && !isLoading
        ? _mapAuthError(authState.error!)
        : null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final ambientTint = switch (_activeIndex) {
      0 => notColors.tile1,
      1 => notColors.tile2,
      _ => notColors.agentSoft,
    };

    final activeTitle = switch (_activeIndex) {
      0 => AppStrings.welcomeSlide1Title,
      1 => AppStrings.welcomeSlide2Title,
      _ => AppStrings.welcomeSlide3Title,
    };

    final activeBody = switch (_activeIndex) {
      0 => AppStrings.welcomeSlide1Body,
      1 => AppStrings.welcomeSlide2Body,
      _ => AppStrings.welcomeSlide3Body,
    };

    return Scaffold(
      backgroundColor: scheme.surface,
      body: AnimatedContainer(
        duration: disableAnimations ? Duration.zero : NotDuration.normal,
        curve: NotCurves.standard,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              ambientTint.withValues(alpha: 0.55),
              ambientTint.withValues(alpha: 0.14),
              scheme.surface,
            ],
            stops: const [0.0, 0.45, 0.85],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  NotSpacing.xl,
                  NotSpacing.lg,
                  NotSpacing.sm,
                ),
                child: Column(
                  children: [
                    const NotBrandMark(size: 40, withBackground: true),
                    const SizedBox(height: NotSpacing.xs),
                    Text(
                      AppStrings.appName,
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slideCount,
                  onPageChanged: (index) {
                    setState(() => _activeIndex = index);
                  },
                  itemBuilder: (context, index) {
                    final isActive = index == _activeIndex;
                    final stageColor = switch (index) {
                      0 => notColors.tile1,
                      1 => notColors.tile2,
                      _ => notColors.agentSoft,
                    };
                    final stageChild = switch (index) {
                      0 => const _ProjectsPreviewStage(),
                      1 => const _NotesPreviewStage(),
                      _ => const _AgentPreviewStage(),
                    };
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: NotSpacing.xs,
                          vertical: NotSpacing.sm,
                        ),
                        child: AnimatedScale(
                          scale: isActive ? 1.0 : 0.94,
                          duration: disableAnimations
                              ? Duration.zero
                              : NotDuration.normal,
                          curve: NotCurves.standard,
                          child: AnimatedOpacity(
                            opacity: isActive ? 1.0 : 0.65,
                            duration: disableAnimations
                                ? Duration.zero
                                : NotDuration.normal,
                            child: Container(
                              padding: const EdgeInsets.all(NotSpacing.lg),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow.withValues(
                                  alpha: 0.92,
                                ),
                                borderRadius: BorderRadius.circular(
                                  NotRadius.xl4,
                                ),
                                border: Border.all(
                                  color: stageColor.withValues(alpha: 0.9),
                                  width: 1.5,
                                ),
                                boxShadow: NotShadows.floating(scheme),
                              ),
                              child: stageChild,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.xl,
                  NotSpacing.sm,
                  NotSpacing.xl,
                  NotSpacing.xs,
                ),
                child: AnimatedSwitcher(
                  duration: disableAnimations
                      ? Duration.zero
                      : NotDuration.fast,
                  child: Column(
                    key: ValueKey<int>(_activeIndex),
                    children: [
                      Text(
                        activeTitle,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: NotSpacing.xs),
                      Text(
                        activeBody,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: NotSpacing.xs),
              _SlideDots(
                count: _slideCount,
                activeIndex: _activeIndex,
                onSelect: _goToSlide,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  NotSpacing.sm,
                  NotSpacing.lg,
                  NotSpacing.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (errorMessage != null) ...[
                      _AuthErrorBanner(message: errorMessage),
                      const SizedBox(height: NotSpacing.md),
                    ],
                    NotButton(
                      label: AppStrings.signInWithGoogle,
                      icon: LucideIcons.logIn,
                      size: NotButtonSize.lg,
                      expand: true,
                      isLoading: isLoading,
                      onPressed: () {
                        ref
                            .read(authControllerProvider.notifier)
                            .signInWithGoogle();
                      },
                    ),
                    const SizedBox(height: NotSpacing.sm),
                    Text(
                      AppStrings.welcomeSignInHint,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectsPreviewStage extends StatelessWidget {
  const _ProjectsPreviewStage();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(NotSpacing.xs),
              decoration: BoxDecoration(
                color: notColors.tile1,
                borderRadius: BorderRadius.circular(NotRadius.lg),
              ),
              child: Icon(
                LucideIcons.folderKanban,
                size: NotIconSize.md,
                color: notColors.tileForeground,
              ),
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: Text(
                AppStrings.generalProjectName,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const NotBadge(
              label: AppStrings.statusDoing,
              icon: LucideIcons.clock,
              variant: NotBadgeVariant.doing,
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.md),
        const NotProgressBar(value: 0.62, semanticLabel: AppStrings.statusDone),
        const SizedBox(height: NotSpacing.md),
        _MiniTaskRow(
          icon: LucideIcons.circleCheck,
          iconColor: notColors.success,
          label: AppStrings.statusDone,
          trailingColor: notColors.successSoft,
        ),
        const SizedBox(height: NotSpacing.xs),
        _MiniTaskRow(
          icon: LucideIcons.clock,
          iconColor: notColors.warning,
          label: AppStrings.statusDoing,
          trailingColor: notColors.warningSoft,
        ),
        const SizedBox(height: NotSpacing.xs),
        _MiniTaskRow(
          icon: LucideIcons.circle,
          iconColor: scheme.onSurfaceVariant,
          label: AppStrings.statusTodo,
          trailingColor: scheme.surfaceContainerHighest,
        ),
      ],
    );
  }
}

class _MiniTaskRow extends StatelessWidget {
  const _MiniTaskRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.trailingColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color trailingColor;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.md,
        vertical: NotSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(NotRadius.xl2),
      ),
      child: Row(
        children: [
          Icon(icon, size: NotIconSize.sm, color: iconColor),
          const SizedBox(width: NotSpacing.sm),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(NotRadius.full),
              ),
            ),
          ),
          const SizedBox(width: NotSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: NotSpacing.sm,
              vertical: NotSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: trailingColor,
              borderRadius: BorderRadius.circular(NotRadius.full),
            ),
            child: Text(label, style: context.textTheme.labelSmall),
          ),
        ],
      ),
    );
  }
}

class _NotesPreviewStage extends StatelessWidget {
  const _NotesPreviewStage();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final notColors = context.notColors;
    final scheme = context.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(NotSpacing.xs),
              decoration: BoxDecoration(
                color: notColors.tile2,
                borderRadius: BorderRadius.circular(NotRadius.lg),
              ),
              child: Icon(
                LucideIcons.notebookPen,
                size: NotIconSize.md,
                color: notColors.tileForeground,
              ),
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: Text(
                AppStrings.noteTitleLabel,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.md),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(NotSpacing.md),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(NotRadius.xl2),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.gitBranch,
                    size: NotIconSize.sm,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: NotSpacing.xs),
                  Expanded(
                    child: Text(
                      AppStrings.welcomePreviewDiagramLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NotSpacing.md),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: NotSpacing.xs,
                runSpacing: NotSpacing.xs,
                children: [
                  _MiniFlowNode(label: AppStrings.statusTodo),
                  Icon(
                    LucideIcons.arrowRight,
                    size: NotIconSize.xs,
                    color: scheme.onSurfaceVariant,
                  ),
                  _MiniFlowNode(label: AppStrings.statusDoing),
                  Icon(
                    LucideIcons.arrowRight,
                    size: NotIconSize.xs,
                    color: scheme.onSurfaceVariant,
                  ),
                  _MiniFlowNode(label: AppStrings.statusDone),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: NotSpacing.md),
        const Wrap(
          spacing: NotSpacing.xs,
          runSpacing: NotSpacing.xs,
          children: [
            NotBadge(
              label: AppStrings.noteModeRead,
              icon: LucideIcons.bookOpen,
              variant: NotBadgeVariant.primarySoft,
            ),
            NotBadge(
              label: AppStrings.noteModeEdit,
              icon: LucideIcons.pencil,
              variant: NotBadgeVariant.neutral,
            ),
            NotBadge(
              label: AppStrings.noteModeSource,
              icon: LucideIcons.code,
              variant: NotBadgeVariant.neutral,
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniFlowNode extends StatelessWidget {
  const _MiniFlowNode({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.sm,
        vertical: NotSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(NotRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(label, style: context.textTheme.labelSmall),
    );
  }
}

class _AgentPreviewStage extends StatelessWidget {
  const _AgentPreviewStage();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final notColors = context.notColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(NotSpacing.xs),
              decoration: BoxDecoration(
                color: notColors.agentSoft,
                borderRadius: BorderRadius.circular(NotRadius.lg),
              ),
              child: Icon(
                LucideIcons.bot,
                size: NotIconSize.md,
                color: notColors.agentSoftForeground,
              ),
            ),
            const SizedBox(width: NotSpacing.sm),
            const NotBadge(
              label: AppStrings.welcomePreviewMcpLabel,
              icon: LucideIcons.shieldCheck,
              variant: NotBadgeVariant.agent,
            ),
          ],
        ),
        const SizedBox(height: NotSpacing.md),
        Container(
          padding: const EdgeInsets.all(NotSpacing.md),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(NotRadius.xl2),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.squareCheck,
                size: NotIconSize.md,
                color: notColors.agent,
              ),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.welcomePreviewAgentTaskLabel,
                  style: textTheme.titleSmall,
                ),
              ),
              const NotBadge(
                label: AppStrings.statusDoing,
                variant: NotBadgeVariant.doing,
              ),
            ],
          ),
        ),
        const SizedBox(height: NotSpacing.sm),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.md,
            vertical: NotSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: notColors.agentSoft.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(NotRadius.xl2),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.link2,
                size: NotIconSize.sm,
                color: notColors.agentSoftForeground,
              ),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.agentActionLinkTaskNote,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: notColors.agentSoftForeground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SlideDots extends StatelessWidget {
  const _SlideDots({
    required this.count,
    required this.activeIndex,
    required this.onSelect,
  });

  final int count;
  final int activeIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NotDuration.fast;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < count; index++)
          Semantics(
            button: true,
            selected: index == activeIndex,
            label: '${AppStrings.welcomeSlideIndicator} ${index + 1}',
            onTap: () => onSelect(index),
            excludeSemantics: true,
            child: InkWell(
              onTap: () => onSelect(index),
              borderRadius: BorderRadius.circular(NotRadius.full),
              focusColor: scheme.primary.withValues(alpha: 0.12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: NotSizes.minTouchTarget,
                  minHeight: NotSizes.minTouchTarget,
                ),
                child: Center(
                  child: AnimatedContainer(
                    duration: duration,
                    curve: NotCurves.standard,
                    width: index == activeIndex ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: index == activeIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(NotRadius.full),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AuthErrorBanner extends StatelessWidget {
  const _AuthErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: NotSpacing.md,
          vertical: NotSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(NotRadius.xl2),
          border: Border.all(
            color: scheme.onErrorContainer.withValues(alpha: 0.12),
            width: NotBorder.width,
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.circleAlert,
              size: NotIconSize.md,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: textTheme.labelMedium?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
