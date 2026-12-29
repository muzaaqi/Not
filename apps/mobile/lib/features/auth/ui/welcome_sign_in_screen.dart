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
  final PageController _pageController = PageController();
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

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NotSpacing.lg,
                NotSpacing.lg,
                NotSpacing.lg,
                NotSpacing.xs,
              ),
              child: Row(
                children: [
                  const NotBrandMark(size: 32, withBackground: true),
                  const SizedBox(width: NotSpacing.sm),
                  Text(AppStrings.appName, style: textTheme.titleLarge),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _activeIndex = index);
                },
                children: [
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide1Title,
                    body: AppStrings.welcomeSlide1Body,
                    stageColor: notColors.tile1,
                    preview: const _ProjectsPreviewStage(),
                  ),
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide2Title,
                    body: AppStrings.welcomeSlide2Body,
                    stageColor: notColors.tile2,
                    preview: const _NotesPreviewStage(),
                  ),
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide3Title,
                    body: AppStrings.welcomeSlide3Body,
                    stageColor: notColors.agentSoft,
                    preview: const _AgentPreviewStage(),
                  ),
                ],
              ),
            ),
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
    );
  }
}

class _WelcomeSlide extends StatelessWidget {
  const _WelcomeSlide({
    required this.title,
    required this.body,
    required this.stageColor,
    required this.preview,
  });

  final String title;
  final String body;
  final Color stageColor;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.lg,
            vertical: NotSpacing.md,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - NotSpacing.xl).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(NotSpacing.lg),
                  decoration: BoxDecoration(
                    color: stageColor,
                    borderRadius: BorderRadius.circular(NotRadius.xl4),
                  ),
                  child: preview,
                ),
                const SizedBox(height: NotSpacing.xl),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: NotSpacing.sm),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NotSpacing.sm,
                  ),
                  child: Text(
                    body,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
        NotCard(
          size: NotCardSize.sm,
          showShadow: false,
          borderColor: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    LucideIcons.folderKanban,
                    size: NotIconSize.md,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: NotSpacing.sm),
                  Expanded(
                    child: Text(
                      AppStrings.generalProjectName,
                      style: textTheme.titleMedium,
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: NotIconSize.sm,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: NotSpacing.md),
              const Wrap(
                spacing: NotSpacing.xs,
                runSpacing: NotSpacing.xs,
                children: [
                  NotBadge(
                    label: AppStrings.statusTodo,
                    icon: LucideIcons.circle,
                    variant: NotBadgeVariant.todo,
                  ),
                  NotBadge(
                    label: AppStrings.statusDoing,
                    icon: LucideIcons.clock,
                    variant: NotBadgeVariant.doing,
                  ),
                  NotBadge(
                    label: AppStrings.statusDone,
                    icon: LucideIcons.circleCheck,
                    variant: NotBadgeVariant.done,
                  ),
                ],
              ),
              const SizedBox(height: NotSpacing.md),
              const NotProgressBar(
                value: 0.62,
                semanticLabel: AppStrings.statusDone,
              ),
            ],
          ),
        ),
        const SizedBox(height: NotSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: NotSpacing.md,
                  vertical: NotSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.clock,
                      size: NotIconSize.sm,
                      color: notColors.warning,
                    ),
                    const SizedBox(width: NotSpacing.xs),
                    Expanded(
                      child: Text(
                        AppStrings.statusDoing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: NotSpacing.sm),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: NotSpacing.md,
                  vertical: NotSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(NotRadius.xl2),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.circleCheck,
                      size: NotIconSize.sm,
                      color: notColors.success,
                    ),
                    const SizedBox(width: NotSpacing.xs),
                    Expanded(
                      child: Text(
                        AppStrings.statusDone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NotesPreviewStage extends StatelessWidget {
  const _NotesPreviewStage();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final scheme = context.colorScheme;

    return NotCard(
      size: NotCardSize.sm,
      showShadow: false,
      borderColor: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.notebookPen,
                size: NotIconSize.md,
                color: scheme.primary,
              ),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.noteTitleLabel,
                  style: textTheme.titleMedium,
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
      ),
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
        NotCard(
          size: NotCardSize.sm,
          showShadow: false,
          borderColor: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const NotBadge(
                label: AppStrings.welcomePreviewMcpLabel,
                icon: LucideIcons.bot,
                variant: NotBadgeVariant.agent,
              ),
              const SizedBox(height: NotSpacing.md),
              Row(
                children: [
                  Icon(
                    LucideIcons.shieldCheck,
                    size: NotIconSize.md,
                    color: notColors.agent,
                  ),
                  const SizedBox(width: NotSpacing.sm),
                  Expanded(
                    child: Text(
                      AppStrings.welcomePreviewAgentTaskLabel,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NotSpacing.sm),
              const NotBadge(
                label: AppStrings.statusDoing,
                icon: LucideIcons.clock,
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
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(NotRadius.xl2),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.link2,
                size: NotIconSize.sm,
                color: notColors.agent,
              ),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.agentActionLinkTaskNote,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium,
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
