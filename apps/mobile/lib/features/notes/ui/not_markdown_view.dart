import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import 'diagram_view.dart';

class _WikiLinkSyntax extends md.InlineSyntax {
  _WikiLinkSyntax() : super(r'\[\[([^\[\]]+)\]\]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final target = match.group(1)?.trim() ?? '';
    if (target.isEmpty) {
      return false;
    }
    parser.addNode(md.Element.text('wikilink', target));
    return true;
  }
}

class _MermaidCodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final children = element.children;
    md.Element? codeElement;
    if (children != null) {
      for (final child in children) {
        if (child is md.Element && child.tag == 'code') {
          codeElement = child;
          break;
        }
      }
    }
    final targetElement = codeElement ?? element;
    final codeClass = targetElement.attributes['class'];
    if (codeClass == 'language-mermaid') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: NotSpacing.sm),
        child: DiagramView(source: targetElement.textContent),
      );
    }
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      padding: const EdgeInsets.all(NotSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(NotRadius.lg),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text(
          targetElement.textContent.trimRight(),
          style: textTheme.bodySmall?.copyWith(
            fontFamily: 'monospace',
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _WikiLinkBuilder extends MarkdownElementBuilder {
  _WikiLinkBuilder({this.onWikiLinkTap});

  final ValueChanged<String>? onWikiLinkTap;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final target = element.textContent.trim();
    if (target.isEmpty) {
      return null;
    }
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    return Semantics(
      link: true,
      label: target,
      child: InkWell(
        borderRadius: BorderRadius.circular(NotRadius.sm),
        onTap: onWikiLinkTap == null ? null : () => onWikiLinkTap!(target),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: NotSpacing.xs,
            vertical: NotSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: notColors.primarySoft,
            borderRadius: BorderRadius.circular(NotRadius.sm),
          ),
          child: Text(
            target,
            style: textTheme.labelMedium?.copyWith(
              color: notColors.primarySoftForeground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class NotMarkdownView extends StatelessWidget {
  const NotMarkdownView({
    super.key,
    required this.markdown,
    this.onWikiLinkTap,
    this.onExternalLinkTap,
  });

  final String markdown;
  final ValueChanged<String>? onWikiLinkTap;
  final ValueChanged<String>? onExternalLinkTap;

  md.ExtensionSet _extensionSet() {
    final blockSyntaxes = md.ExtensionSet.gitHubFlavored.blockSyntaxes.toList();
    final inlineSyntaxes = <md.InlineSyntax>[
      _WikiLinkSyntax(),
      ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes.where(
        (syntax) => syntax is! md.InlineHtmlSyntax,
      ),
    ];
    return md.ExtensionSet(blockSyntaxes, inlineSyntaxes);
  }

  MarkdownStyleSheet _styleSheet(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final body = textTheme.bodyMedium?.copyWith(color: scheme.onSurface);
    final code = textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      color: scheme.onSurface,
      backgroundColor: scheme.surfaceContainerHighest,
    );

    return MarkdownStyleSheet(
      p: body,
      a: body?.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
      ),
      h1: textTheme.headlineMedium?.copyWith(color: scheme.onSurface),
      h2: textTheme.headlineSmall?.copyWith(color: scheme.onSurface),
      h3: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      h4: textTheme.titleMedium?.copyWith(color: scheme.onSurface),
      h5: textTheme.titleSmall?.copyWith(color: scheme.onSurface),
      h6: textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
      code: code,
      codeblockPadding: EdgeInsets.zero,
      codeblockDecoration: const BoxDecoration(),
      blockquote: body?.copyWith(color: scheme.onSurfaceVariant),
      blockquotePadding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.md,
        vertical: NotSpacing.xs,
      ),
      blockquoteDecoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outline, width: NotBorder.focusWidth),
        ),
      ),
      checkbox: textTheme.bodyMedium?.copyWith(color: scheme.primary),
      tableHead: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
      tableBody: body,
      tableBorder: TableBorder.all(
        color: scheme.outlineVariant,
        width: NotBorder.width,
      ),
      tableCellsPadding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.sm,
        vertical: NotSpacing.xs,
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: scheme.outlineVariant, width: NotBorder.width),
        ),
      ),
      listBullet: body?.copyWith(color: scheme.onSurfaceVariant),
      del: body?.copyWith(
        decoration: TextDecoration.lineThrough,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  void _handleLinkTap(String text, String? href, String title) {
    if (href == null || onExternalLinkTap == null) {
      return;
    }
    final uri = Uri.tryParse(href.trim());
    if (uri == null) {
      return;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      onExternalLinkTap!(uri.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: markdown,
      selectable: false,
      softLineBreak: true,
      extensionSet: _extensionSet(),
      styleSheet: _styleSheet(context),
      onTapLink: _handleLinkTap,
      imageBuilder: (uri, title, alt) {
        final label = (alt != null && alt.trim().isNotEmpty)
            ? alt.trim()
            : uri.toString();
        return Text(
          '[$label]',
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        );
      },
      builders: <String, MarkdownElementBuilder>{
        'pre': _MermaidCodeBlockBuilder(),
        'wikilink': _WikiLinkBuilder(onWikiLinkTap: onWikiLinkTap),
      },
    );
  }
}
