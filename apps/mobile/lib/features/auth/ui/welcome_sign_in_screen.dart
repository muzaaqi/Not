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
    final normalized = error.toString().toLowerCase();
    if (normalized.contains('cancel')) {
      return AppStrings.signInCancelled;
    }
    return AppStrings.signInFailed;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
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
                NotSpacing.sm,
              ),
              child: Row(
                children: [
                  const NotBrandMark(
                    size: 32,
                    withBackground: true,
                    semanticLabel: AppStrings.appName,
                  ),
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
                children: const [
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide1Title,
                    body: AppStrings.welcomeSlide1Body,
                    preview: _ProjectsPreviewCard(),
                  ),
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide2Title,
                    body: AppStrings.welcomeSlide2Body,
                    preview: _NotesPreviewCard(),
                  ),
                  _WelcomeSlide(
                    title: AppStrings.welcomeSlide3Title,
                    body: AppStrings.welcomeSlide3Body,
                    preview: _AgentPreviewCard(),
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
                    style: textTheme.bodySmall,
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
    required this.preview,
  });

  final String title;
  final String body;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.lg,
        vertical: NotSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          preview,
          const SizedBox(height: NotSpacing.xxl),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium,
          ),
          const SizedBox(height: NotSpacing.sm),
          Text(
            body,
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectsPreviewCard extends StatelessWidget {
  const _ProjectsPreviewCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return NotCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.folderKanban,
                size: 18,
                color: context.colorScheme.primary,
              ),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.generalProjectName,
                  style: textTheme.titleMedium,
                ),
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
    );
  }
}

class _NotesPreviewCard extends StatelessWidget {
  const _NotesPreviewCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final scheme = context.colorScheme;

    return NotCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.notebookPen, size: 18, color: scheme.primary),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.noteModeRead,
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
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(NotRadius.md),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.gitBranch,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: NotSpacing.sm),
                Expanded(
                  child: Text(
                    AppStrings.noteModeSource,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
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

class _AgentPreviewCard extends StatelessWidget {
  const _AgentPreviewCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final notColors = context.notColors;

    return NotCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NotBadge(
            label: 'MCP',
            icon: LucideIcons.bot,
            variant: NotBadgeVariant.agent,
          ),
          const SizedBox(height: NotSpacing.md),
          Row(
            children: [
              Icon(LucideIcons.shieldCheck, size: 18, color: notColors.agent),
              const SizedBox(width: NotSpacing.sm),
              Expanded(
                child: Text(
                  AppStrings.statusDoing,
                  style: textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: NotSpacing.sm),
          Text(AppStrings.welcomeSignInHint, style: textTheme.bodySmall),
        ],
      ),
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
              borderRadius: BorderRadius.circular(NotRadius.pill),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: NotSizes.minTouchTarget,
                  minHeight: NotSizes.minTouchTarget,
                ),
                child: Center(
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOut,
                    width: index == activeIndex ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: index == activeIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(NotRadius.pill),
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
          borderRadius: BorderRadius.circular(NotRadius.base),
          border: Border.all(
            color: scheme.onErrorContainer.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.circleAlert,
              size: 18,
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
