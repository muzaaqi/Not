import 'dart:async';

import 'package:flutter/services.dart';
import 'package:highlight/highlight.dart' show Node, highlight;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';

Map<String, TextStyle> _buildHighlightTheme(
  ColorScheme scheme,
  NotColors notColors,
  TextStyle baseStyle,
) {
  return <String, TextStyle>{
    'root': baseStyle.copyWith(color: scheme.onSurface),
    'comment': baseStyle.copyWith(
      color: scheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    ),
    'quote': baseStyle.copyWith(
      color: scheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    ),
    'keyword': baseStyle.copyWith(
      color: scheme.primary,
      fontWeight: FontWeight.w600,
    ),
    'selector-tag': baseStyle.copyWith(color: scheme.primary),
    'literal': baseStyle.copyWith(color: scheme.tertiary),
    'symbol': baseStyle.copyWith(color: scheme.tertiary),
    'string': baseStyle.copyWith(color: notColors.successSoftForeground),
    'attr': baseStyle.copyWith(color: notColors.warningSoftForeground),
    'attribute': baseStyle.copyWith(color: notColors.warningSoftForeground),
    'number': baseStyle.copyWith(color: scheme.secondary),
    'type': baseStyle.copyWith(color: scheme.tertiary),
    'class': baseStyle.copyWith(color: scheme.tertiary),
    'title': baseStyle.copyWith(color: scheme.primary),
    'function': baseStyle.copyWith(color: scheme.primary),
    'built_in': baseStyle.copyWith(color: scheme.secondary),
    'variable': baseStyle.copyWith(color: scheme.onSurface),
    'deletion': baseStyle.copyWith(color: scheme.error),
    'addition': baseStyle.copyWith(color: notColors.successSoftForeground),
  };
}

List<InlineSpan> _nodesToSpans(
  List<Node>? nodes,
  Map<String, TextStyle> theme,
  TextStyle baseStyle,
) {
  if (nodes == null || nodes.isEmpty) {
    return const <InlineSpan>[];
  }
  final spans = <InlineSpan>[];
  for (final node in nodes) {
    final value = node.value;
    final style = node.className != null
        ? (theme[node.className] ?? baseStyle)
        : baseStyle;
    if (value != null) {
      spans.add(TextSpan(text: value, style: style));
    } else if (node.children != null && node.children!.isNotEmpty) {
      spans.add(
        TextSpan(
          style: style,
          children: _nodesToSpans(node.children, theme, style),
        ),
      );
    }
  }
  return spans;
}

class MarkdownCodeBlock extends StatefulWidget {
  const MarkdownCodeBlock({
    super.key,
    required this.code,
    this.language,
    required this.enableLigatures,
  });

  final String code;
  final String? language;
  final bool enableLigatures;

  @override
  State<MarkdownCodeBlock> createState() => _MarkdownCodeBlockState();
}

class _MarkdownCodeBlockState extends State<MarkdownCodeBlock> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: NotDuration.toast,
          content: Text(AppStrings.codeCopied),
        ),
      );
  }

  String _normalizeLanguageLabel(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return AppStrings.plainCodeLabel.toUpperCase();
    }
    return trimmed.toUpperCase();
  }

  List<InlineSpan> _buildHighlightedSpans(
    TextStyle baseStyle,
    ColorScheme scheme,
    NotColors notColors,
  ) {
    final rawLanguage = widget.language?.trim().toLowerCase();
    if (rawLanguage == null || rawLanguage.isEmpty) {
      return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
    }
    try {
      final result = highlight.parse(widget.code, language: rawLanguage);
      final theme = _buildHighlightTheme(scheme, notColors, baseStyle);
      final spans = _nodesToSpans(result.nodes, theme, baseStyle);
      if (spans.isEmpty) {
        return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
      }
      return spans;
    } on Object {
      return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final codeStyle = NotTypography.monoStyle(
      textTheme.bodySmall,
      enableLigatures: widget.enableLigatures,
      color: scheme.onSurface,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(NotRadius.lg),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: NotBorder.width,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.only(
              left: NotSpacing.md,
              right: NotSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(NotRadius.lg),
              ),
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                  width: NotBorder.width,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _normalizeLanguageLabel(widget.language),
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: AppStrings.copyCodeLabel,
                  child: IconButton(
                    constraints: const BoxConstraints(
                      minWidth: NotSizes.minTouchTarget,
                      minHeight: NotSizes.minTouchTarget,
                    ),
                    tooltip: AppStrings.copyCodeLabel,
                    icon: Icon(
                      _copied ? LucideIcons.check : LucideIcons.copy,
                      size: NotIconSize.sm,
                      color: _copied
                          ? notColors.successSoftForeground
                          : scheme.onSurfaceVariant,
                    ),
                    onPressed: _copyCode,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(NotSpacing.md),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text.rich(
                TextSpan(
                  style: codeStyle,
                  children: _buildHighlightedSpans(
                    codeStyle,
                    scheme,
                    notColors,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
