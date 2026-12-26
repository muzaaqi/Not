import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

class LiveMarkdownEditingController extends TextEditingController {
  LiveMarkdownEditingController({super.text, bool livePreviewEnabled = true})
    : _livePreviewEnabled = livePreviewEnabled;

  bool _livePreviewEnabled;

  bool get livePreviewEnabled => _livePreviewEnabled;

  set livePreviewEnabled(bool value) {
    if (_livePreviewEnabled == value) {
      return;
    }
    _livePreviewEnabled = value;
    notifyListeners();
  }

  static final RegExp _headingPattern = RegExp(r'^(#{1,3} )');
  static final RegExp _checklistPattern = RegExp(r'^(- \[[ xX]\] )');
  static final RegExp _quotePattern = RegExp(r'^(> )');
  static final RegExp _inlinePattern = RegExp(
    r'(\*\*[^*\n]+\*\*|\*[^*\n]+\*|~~[^~\n]+~~|`[^`\n]+`|\[\[[^\[\]\n]+\]\])',
  );

  int _lineIndexForOffset(String text, int offset) {
    if (offset < 0 || text.isEmpty) {
      return -1;
    }
    final clamped = offset.clamp(0, text.length);
    var line = 0;
    for (var index = 0; index < clamped; index++) {
      if (text.codeUnitAt(index) == 0x0A) {
        line++;
      }
    }
    return line;
  }

  TextStyle _hiddenMarkerStyle(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(
      fontSize: 0.01,
      color: Colors.transparent,
    );
  }

  TextStyle _revealedMarkerStyle(TextStyle? base, ColorScheme scheme) {
    return (base ?? const TextStyle()).copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
  }

  List<TextSpan> _buildInlineSpans({
    required String content,
    required TextStyle? baseStyle,
    required bool revealMarkers,
    required ColorScheme scheme,
    required NotColors notColors,
  }) {
    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in _inlinePattern.allMatches(content)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: content.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }

      final token = match.group(0)!;
      final markerStyle = revealMarkers
          ? _revealedMarkerStyle(baseStyle, scheme)
          : _hiddenMarkerStyle(baseStyle);

      if (token.startsWith('**') && token.endsWith('**')) {
        spans
          ..add(TextSpan(text: '**', style: markerStyle))
          ..add(
            TextSpan(
              text: token.substring(2, token.length - 2),
              style: (baseStyle ?? const TextStyle()).copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          )
          ..add(TextSpan(text: '**', style: markerStyle));
      } else if (token.startsWith('~~') && token.endsWith('~~')) {
        spans
          ..add(TextSpan(text: '~~', style: markerStyle))
          ..add(
            TextSpan(
              text: token.substring(2, token.length - 2),
              style: (baseStyle ?? const TextStyle()).copyWith(
                decoration: TextDecoration.lineThrough,
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
          ..add(TextSpan(text: '~~', style: markerStyle));
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans
          ..add(TextSpan(text: '*', style: markerStyle))
          ..add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: (baseStyle ?? const TextStyle()).copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          )
          ..add(TextSpan(text: '*', style: markerStyle));
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans
          ..add(TextSpan(text: '`', style: markerStyle))
          ..add(
            TextSpan(
              text: token.substring(1, token.length - 1),
              style: (baseStyle ?? const TextStyle()).copyWith(
                fontFamily: 'monospace',
                backgroundColor: scheme.surfaceContainerHighest,
                color: scheme.onSurface,
              ),
            ),
          )
          ..add(TextSpan(text: '`', style: markerStyle));
      } else if (token.startsWith('[[') && token.endsWith(']]')) {
        spans
          ..add(TextSpan(text: '[[', style: markerStyle))
          ..add(
            TextSpan(
              text: token.substring(2, token.length - 2),
              style: (baseStyle ?? const TextStyle()).copyWith(
                color: notColors.primarySoftForeground,
                backgroundColor: notColors.primarySoft,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
          ..add(TextSpan(text: ']]', style: markerStyle));
      } else {
        spans.add(TextSpan(text: token, style: baseStyle));
      }

      cursor = match.end;
    }

    if (cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor), style: baseStyle));
    }

    return spans;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final fullText = text;
    if (!_livePreviewEnabled || fullText.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final scheme = context.colorScheme;
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    final activeLine = selection.isValid
        ? _lineIndexForOffset(fullText, selection.extentOffset)
        : -1;
    final composingLine = withComposing && value.composing.isValid
        ? _lineIndexForOffset(fullText, value.composing.start)
        : -1;

    final children = <TextSpan>[];
    var lineIndex = 0;
    var start = 0;
    var insideFence = false;

    while (start <= fullText.length) {
      final newlineIndex = fullText.indexOf('\n', start);
      final lineEnd = newlineIndex == -1 ? fullText.length : newlineIndex;
      final line = fullText.substring(start, lineEnd);
      final hasNewline = newlineIndex != -1;
      final revealMarkers = lineIndex == activeLine || lineIndex == composingLine;

      if (line.trimLeft().startsWith('```')) {
        insideFence = !insideFence;
        children.add(
          TextSpan(
            text: line,
            style: revealMarkers
                ? _revealedMarkerStyle(
                    style?.copyWith(fontFamily: 'monospace'),
                    scheme,
                  )
                : style?.copyWith(
                    fontFamily: 'monospace',
                    color: scheme.onSurfaceVariant,
                  ),
          ),
        );
      } else if (insideFence) {
        children.add(
          TextSpan(
            text: line,
            style: (style ?? const TextStyle()).copyWith(
              fontFamily: 'monospace',
              backgroundColor: scheme.surfaceContainerHighest,
              color: scheme.onSurface,
            ),
          ),
        );
      } else {
        final headingMatch = _headingPattern.firstMatch(line);
        final checklistMatch = _checklistPattern.firstMatch(line);
        final quoteMatch = _quotePattern.firstMatch(line);

        if (headingMatch != null) {
          final prefix = headingMatch.group(1)!;
          final level = prefix.trim().length;
          final headingStyle = switch (level) {
            1 => textTheme.headlineMedium?.copyWith(color: scheme.onSurface),
            2 => textTheme.headlineSmall?.copyWith(color: scheme.onSurface),
            _ => textTheme.titleLarge?.copyWith(color: scheme.onSurface),
          };
          children
            ..add(
              TextSpan(
                text: prefix,
                style: revealMarkers
                    ? _revealedMarkerStyle(headingStyle, scheme)
                    : _hiddenMarkerStyle(headingStyle),
              ),
            )
            ..addAll(
              _buildInlineSpans(
                content: line.substring(prefix.length),
                baseStyle: headingStyle,
                revealMarkers: revealMarkers,
                scheme: scheme,
                notColors: notColors,
              ),
            );
        } else if (checklistMatch != null) {
          final prefix = checklistMatch.group(1)!;
          final isChecked = prefix.contains('x') || prefix.contains('X');
          final itemStyle = isChecked
              ? (style ?? const TextStyle()).copyWith(
                  decoration: TextDecoration.lineThrough,
                  color: scheme.onSurfaceVariant,
                )
              : style;
          children
            ..add(
              TextSpan(
                text: prefix,
                style: _revealedMarkerStyle(style, scheme),
              ),
            )
            ..addAll(
              _buildInlineSpans(
                content: line.substring(prefix.length),
                baseStyle: itemStyle,
                revealMarkers: revealMarkers,
                scheme: scheme,
                notColors: notColors,
              ),
            );
        } else if (quoteMatch != null) {
          final prefix = quoteMatch.group(1)!;
          final quoteStyle = (style ?? const TextStyle()).copyWith(
            color: scheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          );
          children
            ..add(
              TextSpan(
                text: prefix,
                style: revealMarkers
                    ? _revealedMarkerStyle(quoteStyle, scheme)
                    : _hiddenMarkerStyle(quoteStyle),
              ),
            )
            ..addAll(
              _buildInlineSpans(
                content: line.substring(prefix.length),
                baseStyle: quoteStyle,
                revealMarkers: revealMarkers,
                scheme: scheme,
                notColors: notColors,
              ),
            );
        } else {
          children.addAll(
            _buildInlineSpans(
              content: line,
              baseStyle: style,
              revealMarkers: revealMarkers,
              scheme: scheme,
              notColors: notColors,
            ),
          );
        }
      }

      if (hasNewline) {
        children.add(TextSpan(text: '\n', style: style));
        start = newlineIndex + 1;
        lineIndex++;
      } else {
        break;
      }
    }

    return TextSpan(style: style, children: children);
  }
}
