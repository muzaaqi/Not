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
              ambientTint.withValues(alpha: 0.65),
              ambientTint.withValues(alpha: 0.18),
              scheme.surface,
            ],
            stops: const [0.0, 0.45, 0.82],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  NotSpacing.lg,
                  NotSpacing.lg,
                  NotSpacing.xs,
                ),
                child: Column(
                  children: [
                    const NotBrandMark(size: 38, withBackground: true),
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
                    return switch (index) {
                      0 => const _ProjectsFloatingStage(),
                      1 => const _NotesFloatingStage(),
                      _ => const _AgentFloatingStage(),
                    };
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.xl,
                  NotSpacing.xs,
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
              _SlideDots(
                count: _slideCount,
                activeIndex: _activeIndex,
                onSelect: _goToSlide,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NotSpacing.lg,
                  NotSpacing.xs,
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
                      leading: const _GoogleMark(size: 18),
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

class _GoogleMark extends StatelessWidget {
  const _GoogleMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleMarkPainter(color: context.colorScheme.onPrimary),
      ),
    );
  }
}

class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale, scale);

    final path = Path()
      ..moveTo(21.35, 11.1)
      ..lineTo(12.18, 11.1)
      ..lineTo(12.18, 14.9)
      ..lineTo(17.44, 14.9)
      ..cubicTo(17.21, 16.12, 16.51, 17.16, 15.46, 17.86)
      ..lineTo(15.46, 20.32)
      ..lineTo(18.66, 20.32)
      ..cubicTo(20.53, 18.6, 21.61, 16.06, 21.61, 13.06)
      ..cubicTo(21.61, 12.37, 21.52, 11.72, 21.35, 11.1)
      ..close()
      ..moveTo(12.18, 22.0)
      ..cubicTo(14.84, 22.0, 17.07, 21.12, 18.66, 19.62)
      ..lineTo(15.46, 17.16)
      ..cubicTo(14.58, 17.75, 13.47, 18.11, 12.18, 18.11)
      ..cubicTo(9.66, 18.11, 7.52, 16.41, 6.76, 14.12)
      ..lineTo(3.46, 14.12)
      ..lineTo(3.46, 16.67)
      ..cubicTo(5.05, 19.83, 8.35, 22.0, 12.18, 22.0)
      ..close()
      ..moveTo(6.76, 14.12)
      ..cubicTo(6.56, 13.53, 6.45, 12.9, 6.45, 12.25)
      ..cubicTo(6.45, 11.6, 6.56, 10.97, 6.76, 10.38)
      ..lineTo(6.76, 7.83)
      ..lineTo(3.46, 7.83)
      ..cubicTo(2.79, 9.16, 2.41, 10.66, 2.41, 12.25)
      ..cubicTo(2.41, 13.84, 2.79, 15.34, 3.46, 16.67)
      ..lineTo(6.76, 14.12)
      ..close()
      ..moveTo(12.18, 6.39)
      ..cubicTo(13.63, 6.39, 14.92, 6.89, 15.94, 7.86)
      ..lineTo(18.74, 5.06)
      ..cubicTo(17.07, 3.5, 14.84, 2.5, 12.18, 2.5)
      ..cubicTo(8.35, 2.5, 5.05, 4.67, 3.46, 7.83)
      ..lineTo(6.76, 10.38)
      ..cubicTo(7.52, 8.09, 9.66, 6.39, 12.18, 6.39)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoogleMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Tilt3D extends StatelessWidget {
  const _Tilt3D({
    required this.rotateX,
    required this.rotateY,
    required this.rotateZ,
    required this.child,
  });

  final double rotateX;
  final double rotateY;
  final double rotateZ;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(rotateX)
      ..rotateY(rotateY)
      ..rotateZ(rotateZ);
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: child,
    );
  }
}

class _ProjectsFloatingStage extends StatelessWidget {
  const _ProjectsFloatingStage();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;

    return Center(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tilt3D(
              rotateX: 0.08,
              rotateY: -0.06,
              rotateZ: -0.04,
              child: NotCard(
                size: NotCardSize.sm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                    const NotProgressBar(
                      value: 0.62,
                      semanticLabel: AppStrings.statusDone,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: NotSpacing.md),
            _Tilt3D(
              rotateX: 0.06,
              rotateY: 0.08,
              rotateZ: 0.03,
              child: Padding(
                padding: const EdgeInsets.only(left: NotSpacing.lg),
                child: NotCard(
                  size: NotCardSize.sm,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.circleCheck,
                        size: NotIconSize.md,
                        color: notColors.success,
                      ),
                      const SizedBox(width: NotSpacing.sm),
                      Expanded(
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: scheme.outlineVariant,
                            borderRadius: BorderRadius.circular(NotRadius.full),
                          ),
                        ),
                      ),
                      const SizedBox(width: NotSpacing.sm),
                      const NotBadge(
                        label: AppStrings.statusDone,
                        variant: NotBadgeVariant.done,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: NotSpacing.sm),
            _Tilt3D(
              rotateX: -0.05,
              rotateY: -0.06,
              rotateZ: -0.025,
              child: Padding(
                padding: const EdgeInsets.only(right: NotSpacing.xl),
                child: NotCard(
                  size: NotCardSize.sm,
                  color: notColors.tile1,
                  borderColor: Colors.transparent,
                  showShadow: false,
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.circle,
                        size: NotIconSize.md,
                        color: notColors.tileForeground,
                      ),
                      const SizedBox(width: NotSpacing.sm),
                      Expanded(
                        child: Text(
                          AppStrings.statusTodo,
                          style: textTheme.titleSmall?.copyWith(
                            color: notColors.tileForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotesFloatingStage extends StatelessWidget {
  const _NotesFloatingStage();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final notColors = context.notColors;
    final scheme = context.colorScheme;

    return Center(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tilt3D(
              rotateX: 0.08,
              rotateY: 0.06,
              rotateZ: 0.035,
              child: NotCard(
                size: NotCardSize.sm,
                child: Column(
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
                      ),
                      child: Wrap(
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
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: NotSpacing.md),
            _Tilt3D(
              rotateX: -0.06,
              rotateY: -0.08,
              rotateZ: -0.03,
              child: const Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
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
              ),
            ),
          ],
        ),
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

class _AgentFloatingStage extends StatelessWidget {
  const _AgentFloatingStage();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final notColors = context.notColors;

    return Center(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: NotSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Tilt3D(
              rotateX: 0.08,
              rotateY: -0.07,
              rotateZ: -0.035,
              child: NotCard(
                size: NotCardSize.sm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppStrings.welcomePreviewAgentTaskLabel,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const NotBadge(
                          label: AppStrings.statusDoing,
                          variant: NotBadgeVariant.doing,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: NotSpacing.md),
            _Tilt3D(
              rotateX: -0.05,
              rotateY: 0.08,
              rotateZ: 0.035,
              child: Padding(
                padding: const EdgeInsets.only(left: NotSpacing.xl),
                child: NotCard(
                  size: NotCardSize.sm,
                  color: notColors.agentSoft,
                  borderColor: Colors.transparent,
                  showShadow: false,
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
                          style: textTheme.labelLarge?.copyWith(
                            color: notColors.agentSoftForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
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
