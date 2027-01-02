import 'dart:async';

import 'package:flutter/services.dart';
import 'package:highlight/highlight.dart' show Node, highlight;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/theme.dart';

Map<String, TextStyle> _buildHighlightTheme(
  NotCodePalette palette,
  TextStyle baseStyle,
) {
  return <String, TextStyle>{
    'root': baseStyle.copyWith(color: palette.foreground),
    'comment': baseStyle.copyWith(
      color: palette.muted,
      fontStyle: FontStyle.italic,
    ),
    'quote': baseStyle.copyWith(
      color: palette.muted,
      fontStyle: FontStyle.italic,
    ),
    'keyword': baseStyle.copyWith(
      color: palette.keyword,
      fontWeight: FontWeight.w600,
    ),
    'selector-tag': baseStyle.copyWith(color: palette.keyword),
    'literal': baseStyle.copyWith(color: palette.type),
    'symbol': baseStyle.copyWith(color: palette.type),
    'string': baseStyle.copyWith(color: palette.string),
    'attr': baseStyle.copyWith(color: palette.attribute),
    'attribute': baseStyle.copyWith(color: palette.attribute),
    'number': baseStyle.copyWith(color: palette.number),
    'type': baseStyle.copyWith(color: palette.type),
    'class': baseStyle.copyWith(color: palette.type),
    'title': baseStyle.copyWith(color: palette.keyword),
    'function': baseStyle.copyWith(color: palette.keyword),
    'built_in': baseStyle.copyWith(color: palette.number),
    'variable': baseStyle.copyWith(color: palette.foreground),
    'deletion': baseStyle.copyWith(color: palette.deletion),
    'addition': baseStyle.copyWith(color: palette.string),
  };
}

final int _maxHighlightChars = 20000;
final int _maxHighlightRecursionDepth = 32;

List<InlineSpan> _nodesToSpans(
  List<Node>? nodes,
  Map<String, TextStyle> theme,
  TextStyle baseStyle, {
  int depth = 0,
}) {
  if (nodes == null || nodes.isEmpty || depth > _maxHighlightRecursionDepth) {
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
          children: _nodesToSpans(
            node.children,
            theme,
            style,
            depth: depth + 1,
          ),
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
    this.themePreset = CodeThemePreset.appTheme,
  });

  final String code;
  final String? language;
  final bool enableLigatures;
  final CodeThemePreset themePreset;

  @override
  State<MarkdownCodeBlock> createState() => _MarkdownCodeBlockState();
}

class _MarkdownCodeBlockState extends State<MarkdownCodeBlock> {
  bool _copied = false;
  Timer? _resetTimer;
  List<Node>? _cachedNodes;
  String? _cachedCode;
  String? _cachedLanguage;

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
    NotCodePalette palette,
  ) {
    final rawLanguage = widget.language?.trim().toLowerCase();
    if (rawLanguage == null ||
        rawLanguage.isEmpty ||
        widget.code.length > _maxHighlightChars) {
      return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
    }
    if (_cachedCode != widget.code || _cachedLanguage != rawLanguage) {
      _cachedCode = widget.code;
      _cachedLanguage = rawLanguage;
      try {
        _cachedNodes = highlight
            .parse(widget.code, language: rawLanguage)
            .nodes;
      } on Object {
        _cachedNodes = null;
      }
    }
    final nodes = _cachedNodes;
    if (nodes == null || nodes.isEmpty) {
      return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
    }
    final theme = _buildHighlightTheme(palette, baseStyle);
    final spans = _nodesToSpans(nodes, theme, baseStyle);
    if (spans.isEmpty) {
      return <InlineSpan>[TextSpan(text: widget.code, style: baseStyle)];
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final palette = NotCodePalette.resolve(
      widget.themePreset,
      scheme: scheme,
      notColors: notColors,
    );
    final codeStyle = NotTypography.monoStyle(
      textTheme.bodySmall,
      enableLigatures: widget.enableLigatures,
      color: palette.foreground,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(NotRadius.lg),
        border: Border.all(color: palette.border, width: NotBorder.width),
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
              color: palette.headerBackground,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(NotRadius.lg),
              ),
              border: Border(
                bottom: BorderSide(
                  color: palette.border,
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
                      color: palette.muted,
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
                      color: _copied ? palette.string : palette.muted,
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
                  children: _buildHighlightedSpans(codeStyle, palette),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
