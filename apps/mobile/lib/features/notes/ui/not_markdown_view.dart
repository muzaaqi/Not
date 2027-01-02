import 'dart:typed_data';

import 'package:flutter/material.dart' as fm;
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

String _serializeMarkdownNodes(List<md.Node>? nodes) {
  if (nodes == null || nodes.isEmpty) {
    return '';
  }
  final buffer = StringBuffer();
  for (final node in nodes) {
    if (node is md.Text) {
      buffer.write(node.text);
    } else if (node is md.Element) {
      final inner = _serializeMarkdownNodes(node.children);
      switch (node.tag) {
        case 'strong':
          buffer.write('**$inner**');
        case 'em':
          buffer.write('*$inner*');
        case 'code':
          buffer.write('`$inner`');
        case 'del':
          buffer.write('~~$inner~~');
        case 'br':
          buffer.write('\n');
        case 'p':
          buffer.writeln(inner);
        default:
          buffer.write(inner);
      }
    }
  }
  return buffer.toString();
}

class _CalloutBlockBuilder extends MarkdownElementBuilder {
  _CalloutBlockBuilder({required this.enableLigatures});

  final bool enableLigatures;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final serialized = _serializeMarkdownNodes(element.children).trim();
    final raw = serialized.isNotEmpty ? serialized : element.textContent.trim();
    final match = _calloutPattern.firstMatch(raw);
    if (match != null) {
      final type = parseMarkdownCalloutType(match.group(1) ?? '');
      if (type != null) {
        final body = match.group(2)?.trim() ?? '';
        return MarkdownCalloutCard(
          type: type,
          body: body,
          enableLigatures: enableLigatures,
        );
      }
    }
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: NotSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: NotSpacing.md,
        vertical: NotSpacing.xs,
      ),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outline, width: NotBorder.focusWidth),
        ),
      ),
      child: Text(
        element.textContent.trim(),
        style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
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
          rows.add(
            TableRow(
              decoration: isHead
                  ? BoxDecoration(color: scheme.surfaceContainerHigh)
                  : null,
              children: cells,
            ),
          );
        }
      }
    }
    if (rows.isEmpty) {
      return null;
    }
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(NotRadius.md),
            border: Border.all(
              color: scheme.outlineVariant,
              width: NotBorder.width,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NotRadius.md),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder.symmetric(
                inside: BorderSide(
                  color: scheme.outlineVariant,
                  width: NotBorder.width,
                ),
              ),
              children: rows,
            ),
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
      blockquotePadding: EdgeInsets.zero,
      blockquoteDecoration: const BoxDecoration(),
      checkbox: textTheme.bodyMedium?.copyWith(color: scheme.primary),
      tableHead: textTheme.labelLarge?.copyWith(color: scheme.onSurface),
      tableBody: body,
      tableBorder: TableBorder.all(
        color: scheme.outlineVariant,
        width: NotBorder.width,
      ),
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableScrollbarThumbVisibility: false,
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

    return fm.ScrollbarTheme(
      data: const fm.ScrollbarThemeData(
        thickness: WidgetStatePropertyAll<double>(0),
        thumbVisibility: WidgetStatePropertyAll<bool>(false),
      ),
      child: SelectionArea(
        child: MarkdownBody(
          data: markdown,
          selectable: false,
          softLineBreak: true,
          listItemCrossAxisAlignment: MarkdownListItemCrossAxisAlignment.start,
          extensionSet: _extensionSet(),
          styleSheet: _styleSheet(context),
          onTapLink: _handleLinkTap,
          checkboxBuilder: (checked) {
            final currentIndex = checkboxCounter;
            checkboxCounter += 1;
            final lineHeight =
                (context.textTheme.bodyMedium?.fontSize ?? 15) *
                (context.textTheme.bodyMedium?.height ?? 1.45);
            final icon = Padding(
              padding: const EdgeInsets.only(right: NotSpacing.xs),
              child: SizedBox(
                width: 18,
                height: lineHeight,
                child: Center(
                  child: Transform.translate(
                    offset: const Offset(0, 1),
                    child: Icon(
                      checked ? LucideIcons.squareCheck : LucideIcons.square,
                      size: 16,
                      color: checked ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            );
            if (onChecklistToggle == null) {
              return icon;
            }
            return Semantics(
              checked: checked,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(NotRadius.sm),
                onTap: () => onChecklistToggle!(currentIndex),
                child: icon,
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
            'blockquote': _CalloutBlockBuilder(
              enableLigatures: enableLigatures,
            ),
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
