import 'dart:typed_data';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme.dart';
import 'diagram_view.dart';
import 'markdown_callout.dart';
import 'markdown_code_block.dart';
import 'markdown_image_viewer.dart';
import 'markdown_math_syntax.dart';

final RegExp _calloutPattern = RegExp(
  r'^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*([\s\S]*)$',
  caseSensitive: false,
);

class _WikiLinkSyntax extends md.InlineSyntax {
  _WikiLinkSyntax() : super(r'\[\[([^|\[\]]+)(?:\|([^\[\]]+))?\]\]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final target = match.group(1)?.trim() ?? '';
    if (target.isEmpty) {
      return false;
    }
    final alias = match.group(2)?.trim();
    final label = (alias != null && alias.isNotEmpty) ? alias : target;
    final element = md.Element.text('wikilink', label);
    element.attributes['data-target'] = target;
    parser.addNode(element);
    return true;
  }
}

class _MermaidCodeBlockBuilder extends MarkdownElementBuilder {
  _MermaidCodeBlockBuilder({
    required this.enableLigatures,
    required this.codeThemePreset,
  });

  final bool enableLigatures;
  final CodeThemePreset codeThemePreset;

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
    final language = (codeClass != null && codeClass.startsWith('language-'))
        ? codeClass.substring('language-'.length)
        : null;
    return MarkdownCodeBlock(
      code: targetElement.textContent.trimRight(),
      language: language,
      enableLigatures: enableLigatures,
      themePreset: codeThemePreset,
    );
  }
}

class _InlineCodeBuilder extends MarkdownElementBuilder {
  _InlineCodeBuilder({required this.enableLigatures});

  final bool enableLigatures;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final text = element.textContent;
    if (text.contains('\n')) {
      return null;
    }
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.xs,
        vertical: NotSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(NotRadius.sm),
      ),
      child: Text(
        text,
        style: NotTypography.monoStyle(
          textTheme.bodySmall,
          enableLigatures: enableLigatures,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}

class _CalloutBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final raw = element.textContent.trim();
    final match = _calloutPattern.firstMatch(raw);
    if (match == null) {
      return null;
    }
    final type = parseMarkdownCalloutType(match.group(1) ?? '');
    if (type == null) {
      return null;
    }
    final body = match.group(2)?.trim() ?? '';
    return MarkdownCalloutCard(type: type, body: body);
  }
}

class _ScrollableTableBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final rows = <TableRow>[];
    for (final section in element.children ?? const <md.Node>[]) {
      if (section is! md.Element) {
        continue;
      }
      final isHead = section.tag == 'thead';
      for (final rowNode in section.children ?? const <md.Node>[]) {
        if (rowNode is! md.Element || rowNode.tag != 'tr') {
          continue;
        }
        final cells = <Widget>[];
        for (final cellNode in rowNode.children ?? const <md.Node>[]) {
          if (cellNode is! md.Element) {
            continue;
          }
          cells.add(
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NotSpacing.sm,
                vertical: NotSpacing.xs,
              ),
              child: Text(
                cellNode.textContent,
                style: isHead
                    ? textTheme.labelLarge?.copyWith(color: scheme.onSurface)
                    : textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
              ),
            ),
          );
        }
        if (cells.isNotEmpty) {
          rows.add(TableRow(children: cells));
        }
      }
    }
    if (rows.isEmpty) {
      return null;
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(
          color: scheme.outlineVariant,
          width: NotBorder.width,
        ),
        children: rows,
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
    final label = element.textContent.trim();
    final target = (element.attributes['data-target'] ?? label).trim();
    if (target.isEmpty) {
      return null;
    }
    final notColors = context.notColors;
    final textTheme = context.textTheme;
    return Semantics(
      link: true,
      label: label,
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
            label,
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
    this.enableLigatures = true,
    this.codeThemePreset = CodeThemePreset.appTheme,
    this.onWikiLinkTap,
    this.onExternalLinkTap,
    this.onAnchorTap,
    this.onChecklistToggle,
    this.imageLoader,
  });

  final String markdown;
  final bool enableLigatures;
  final CodeThemePreset codeThemePreset;
  final ValueChanged<String>? onWikiLinkTap;
  final ValueChanged<String>? onExternalLinkTap;
  final ValueChanged<String>? onAnchorTap;
  final ValueChanged<int>? onChecklistToggle;
  final Future<Uint8List?> Function(String url)? imageLoader;

  md.ExtensionSet _extensionSet() {
    final blockSyntaxes = <md.BlockSyntax>[
      const BlockMathSyntax(),
      ...md.ExtensionSet.gitHubFlavored.blockSyntaxes.where(
        (syntax) => syntax is! md.HtmlBlockSyntax,
      ),
    ];
    final inlineSyntaxes = <md.InlineSyntax>[
      _WikiLinkSyntax(),
      ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes.where(
        (syntax) => syntax is! md.InlineHtmlSyntax,
      ),
      InlineMathSyntax(),
    ];
    return md.ExtensionSet(blockSyntaxes, inlineSyntaxes);
  }

  MarkdownStyleSheet _styleSheet(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final body = textTheme.bodyMedium?.copyWith(color: scheme.onSurface);
    final code = NotTypography.monoStyle(
      textTheme.bodySmall,
      enableLigatures: enableLigatures,
      color: scheme.onSurface,
      backgroundColor: scheme.surfaceContainerHighest,
    );

    return MarkdownStyleSheet(
      p: body,
      pPadding: const EdgeInsets.only(bottom: NotSpacing.xs),
      blockSpacing: NotSpacing.md,
      listIndent: NotSizes.minTouchTarget,
      a: body?.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
      ),
      h1: textTheme.headlineMedium?.copyWith(color: scheme.onSurface),
      h1Padding: const EdgeInsets.only(
        top: NotSpacing.md,
        bottom: NotSpacing.xs,
      ),
      h2: textTheme.headlineSmall?.copyWith(color: scheme.onSurface),
      h2Padding: const EdgeInsets.only(
        top: NotSpacing.md,
        bottom: NotSpacing.xs,
      ),
      h3: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      h3Padding: const EdgeInsets.only(
        top: NotSpacing.sm,
        bottom: NotSpacing.xxs,
      ),
      h4: textTheme.titleMedium?.copyWith(color: scheme.onSurface),
      h4Padding: const EdgeInsets.only(
        top: NotSpacing.sm,
        bottom: NotSpacing.xxs,
      ),
      h5: textTheme.titleSmall?.copyWith(color: scheme.onSurface),
      h5Padding: const EdgeInsets.only(top: NotSpacing.xs),
      h6: textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
      h6Padding: const EdgeInsets.only(top: NotSpacing.xs),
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
      tableColumnWidth: const IntrinsicColumnWidth(),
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
    if (href == null) {
      return;
    }
    final trimmed = href.trim();
    if (trimmed.startsWith('#')) {
      final anchor = trimmed.substring(1).trim();
      if (anchor.isNotEmpty) {
        onAnchorTap?.call(anchor);
      }
      return;
    }
    if (onExternalLinkTap == null) {
      return;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) {
      return;
    }
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      onExternalLinkTap!(uri.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    var checkboxCounter = 0;
    final scheme = context.colorScheme;

    return SelectionArea(
      child: MarkdownBody(
        data: markdown,
        selectable: false,
        softLineBreak: true,
        extensionSet: _extensionSet(),
        styleSheet: _styleSheet(context),
        onTapLink: _handleLinkTap,
        checkboxBuilder: (checked) {
          final currentIndex = checkboxCounter;
          checkboxCounter += 1;
          final icon = Icon(
            checked ? LucideIcons.squareCheck : LucideIcons.square,
            size: NotIconSize.md,
            color: checked ? scheme.primary : scheme.onSurfaceVariant,
          );
          if (onChecklistToggle == null) {
            return Padding(
              padding: const EdgeInsets.only(right: NotSpacing.xs),
              child: icon,
            );
          }
          return Semantics(
            checked: checked,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(NotRadius.sm),
              onTap: () => onChecklistToggle!(currentIndex),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: NotSizes.minTouchTarget,
                  minHeight: NotSizes.minTouchTarget,
                ),
                child: Center(child: icon),
              ),
            ),
          );
        },
        imageBuilder: (uri, title, alt) {
          final label = (alt != null && alt.trim().isNotEmpty)
              ? alt.trim()
              : uri.toString();
          final url = uri.toString();
          if (imageLoader != null && url.startsWith('/attachments/')) {
            return _AuthenticatedAttachmentImage(
              url: url,
              altLabel: label,
              loader: imageLoader!,
            );
          }
          return Text(
            '[$label]',
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
          );
        },
        builders: <String, MarkdownElementBuilder>{
          'pre': _MermaidCodeBlockBuilder(
            enableLigatures: enableLigatures,
            codeThemePreset: codeThemePreset,
          ),
          'code': _InlineCodeBuilder(enableLigatures: enableLigatures),
          'blockquote': _CalloutBlockBuilder(),
          'table': _ScrollableTableBuilder(),
          'wikilink': _WikiLinkBuilder(onWikiLinkTap: onWikiLinkTap),
          'math_inline': MarkdownMathBuilder(
            isBlock: false,
            enableLigatures: enableLigatures,
          ),
          'math_block': MarkdownMathBuilder(
            isBlock: true,
            enableLigatures: enableLigatures,
          ),
        },
      ),
    );
  }
}

class _AuthenticatedAttachmentImage extends StatefulWidget {
  const _AuthenticatedAttachmentImage({
    required this.url,
    required this.altLabel,
    required this.loader,
  });

  final String url;
  final String altLabel;
  final Future<Uint8List?> Function(String url) loader;

  @override
  State<_AuthenticatedAttachmentImage> createState() =>
      _AuthenticatedAttachmentImageState();
}

class _AuthenticatedAttachmentImageState
    extends State<_AuthenticatedAttachmentImage> {
  late Future<Uint8List?> _future = widget.loader(widget.url);

  @override
  void didUpdateWidget(covariant _AuthenticatedAttachmentImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.loader != widget.loader) {
      _future = widget.loader(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            height: 160,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(NotRadius.lg),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(NotSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(NotRadius.lg),
            ),
            child: Text(
              '[${widget.altLabel}]',
              style: context.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          );
        }
        return GestureDetector(
          onTap: () => showMarkdownImageViewer(
            context,
            bytes: bytes,
            altLabel: widget.altLabel,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NotRadius.lg),
            child: Image.memory(
              bytes,
              cacheWidth: 1600,
              fit: BoxFit.contain,
              semanticLabel: widget.altLabel,
              errorBuilder: (_, _, _) => Text(
                '[${widget.altLabel}]',
                style: context.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
