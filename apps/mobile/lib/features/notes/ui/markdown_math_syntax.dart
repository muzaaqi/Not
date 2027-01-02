import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';

class BlockMathSyntax extends md.BlockSyntax {
  const BlockMathSyntax();

  @override
  RegExp get pattern => RegExp(r'^\s*\$\$(.*)$');

  @override
  md.Node? parse(md.BlockParser parser) {
    final firstLine = parser.current.content;
    final match = pattern.firstMatch(firstLine);
    if (match == null) {
      return null;
    }
    final remainder = (match.group(1) ?? '').trim();
    if (remainder.endsWith(r'$$') && remainder.length >= 2) {
      final expression = remainder.substring(0, remainder.length - 2).trim();
      parser.advance();
      return md.Element.text('math_block', expression);
    }

    final buffer = StringBuffer();
    if (remainder.isNotEmpty) {
      buffer.writeln(remainder);
    }
    parser.advance();
    var closed = false;
    while (!parser.isDone) {
      final line = parser.current.content;
      if (line.trim() == r'$$') {
        closed = true;
        parser.advance();
        break;
      }
      if (line.trimRight().endsWith(r'$$')) {
        buffer.writeln(
          line.trimRight().substring(0, line.trimRight().length - 2),
        );
        closed = true;
        parser.advance();
        break;
      }
      buffer.writeln(line);
      parser.advance();
    }
    if (!closed) {
      return md.Element.text('p', firstLine);
    }
    return md.Element.text('math_block', buffer.toString().trim());
  }
}

class InlineMathSyntax extends md.InlineSyntax {
  InlineMathSyntax() : super(r'(?<!\\)\$(?!\s)([^$\n]+?)(?<!\s)\$(?!\d)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final expression = match.group(1)?.trim() ?? '';
    if (expression.isEmpty) {
      return false;
    }
    parser.addNode(md.Element.text('math_inline', expression));
    return true;
  }
}

const int _maxMathExpressionChars = 1500;

class MarkdownMathBuilder extends MarkdownElementBuilder {
  MarkdownMathBuilder({required this.isBlock, required this.enableLigatures});

  final bool isBlock;
  final bool enableLigatures;

  @override
  bool isBlockElement() => isBlock;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final expression = element.textContent.trim();
    if (expression.isEmpty) {
      return null;
    }
    final fallbackStyle = NotTypography.monoStyle(
      textTheme.bodySmall,
      enableLigatures: enableLigatures,
      color: scheme.onSurfaceVariant,
    );
    final rawText = Text(
      isBlock ? '\$\$$expression\$\$' : '\$$expression\$',
      style: fallbackStyle,
    );
    final widget = expression.length > _maxMathExpressionChars
        ? rawText
        : Math.tex(
            expression,
            mathStyle: isBlock ? MathStyle.display : MathStyle.text,
            textStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
            onErrorFallback: (_) => rawText,
          );
    if (!isBlock) {
      return widget;
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.md,
        vertical: NotSpacing.sm,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: widget,
      ),
    );
  }
}
