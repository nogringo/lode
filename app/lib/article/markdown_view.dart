import 'package:flutter/gestures.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../feed/image_viewer.dart';
import '../feed/note_content.dart';
import '../feed/note_view.dart';
import '../l10n/app_localizations.dart';
import '../nostr/profile.dart';

/// A NIP-23 article's Markdown, in white on the app's black.
class MarkdownView extends StatefulWidget {
  const MarkdownView({
    super.key,
    required this.markdown,
    this.fontSize = 17,
    this.mentioned = const {},
  });

  final String markdown;
  final double fontSize;

  /// Profiles of the people [markdown] may mention, by pubkey.
  final Map<String, Profile> mentioned;

  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  late List<md.Node> _nodes = _parse(widget.markdown);
  final _taps = <Uri, TapGestureRecognizer>{};

  static List<md.Node> _parse(String markdown) => md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  ).parse(markdown);

  @override
  void didUpdateWidget(MarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown != widget.markdown) {
      _nodes = _parse(widget.markdown);
    }
  }

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  double get _gap => widget.fontSize * 0.8;

  TextStyle get _code => TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: const ['Menlo', 'Courier'],
    fontSize: widget.fontSize * 0.85,
    backgroundColor: Colors.white12,
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: TextStyle(
        color: Colors.white,
        fontSize: widget.fontSize,
        height: 1.5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _flow(_nodes),
      ),
    );
  }

  /// Blocks as they come, and the inline nodes between them as paragraphs.
  List<Widget> _flow(List<md.Node> nodes) {
    final widgets = <Widget>[];
    final inline = <md.Node>[];
    void endParagraph() {
      final text = inline
          .map((node) => _plain(node.textContent, widget.mentioned))
          .join();
      if (text.trim().isNotEmpty) {
        widgets.add(_spaced(Text.rich(TextSpan(children: _spans(inline)))));
      }
      inline.clear();
    }

    for (final node in nodes) {
      switch (node) {
        case md.Element(tag: 'img'):
          endParagraph();
          widgets.add(_image(node));
        case md.Element(:final tag) when _blockTags.contains(tag):
          endParagraph();
          widgets.addAll(_block(node));
        default:
          inline.add(node);
      }
    }
    endParagraph();
    return widgets;
  }

  List<Widget> _block(md.Element element) {
    final children = element.children ?? const <md.Node>[];
    return switch (element.tag) {
      'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6' => [_heading(element)],
      'blockquote' => [
        _spaced(
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 3,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white70),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _flow(children),
                ),
              ),
            ),
          ),
        ),
      ],
      'ul' || 'ol' => [_list(element)],
      'pre' => [_codeBlock(element)],
      'hr' => [const Divider(color: Colors.white24, height: 32)],
      'table' => [_table(element)],
      _ => _flow(children),
    };
  }

  Widget _spaced(Widget child) => Padding(
    padding: EdgeInsets.only(bottom: _gap),
    child: child,
  );

  Widget _heading(md.Element heading) {
    final scale = switch (heading.tag) {
      'h1' => 1.6,
      'h2' => 1.4,
      'h3' => 1.2,
      _ => 1.05,
    };
    return Padding(
      padding: EdgeInsets.only(top: _gap / 2, bottom: _gap),
      child: Text.rich(
        TextSpan(children: _spans(heading.children ?? const [])),
        style: TextStyle(
          fontSize: widget.fontSize * scale,
          fontWeight: FontWeight.bold,
          height: 1.25,
        ),
      ),
    );
  }

  Widget _list(md.Element list) {
    final ordered = list.tag == 'ol';
    final start = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = [
      for (final node in list.children ?? const <md.Node>[])
        if (node is md.Element && node.tag == 'li') node,
    ];
    return _spaced(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, item) in items.indexed)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: widget.fontSize * 1.6,
                  child: Text(ordered ? '${start + index}.' : '•'),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _flow(item.children ?? const []),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _codeBlock(md.Element pre) {
    return _spaced(
      DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(8),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          child: Text(
            pre.textContent.trimRight(),
            style: _code.copyWith(backgroundColor: Colors.transparent),
          ),
        ),
      ),
    );
  }

  Widget _table(md.Element table) {
    final rows = <List<md.Element>>[
      for (final row in _descendants(table, 'tr'))
        [
          for (final cell in row.children ?? const <md.Node>[])
            if (cell is md.Element) cell,
        ],
    ];
    final columns = rows.fold(
      0,
      (most, row) => row.length > most ? row.length : most,
    );
    if (columns == 0) return const SizedBox.shrink();
    return _spaced(
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: Colors.white24),
          children: [
            for (final row in rows)
              TableRow(
                children: [
                  for (var i = 0; i < columns; i++)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: i < row.length
                            ? Text.rich(
                                TextSpan(
                                  children: _spans(row[i].children ?? const []),
                                ),
                                style: row[i].tag == 'th'
                                    ? const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      )
                                    : null,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _image(md.Element image) {
    final url = Uri.tryParse(image.attributes['src'] ?? '');
    if (url == null || !url.hasScheme) return const SizedBox.shrink();
    return _spaced(
      GestureDetector(
        onTap: () => openImages(context, [url]),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image(
            image: feedImage(context, url),
            fit: BoxFit.fitWidth,
            semanticLabel: image.attributes['alt'],
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }

  List<InlineSpan> _spans(Iterable<md.Node> nodes) => [
    for (final node in nodes) _span(node),
  ];

  InlineSpan _span(md.Node node) {
    if (node is! md.Element) {
      return TextSpan(text: _plain(node.textContent, widget.mentioned));
    }
    final children = _spans(node.children ?? const []);
    return switch (node.tag) {
      'br' => const TextSpan(text: '\n'),
      'em' => TextSpan(
        style: const TextStyle(fontStyle: FontStyle.italic),
        children: children,
      ),
      'strong' => TextSpan(
        style: const TextStyle(fontWeight: FontWeight.bold),
        children: children,
      ),
      'del' => TextSpan(
        style: const TextStyle(decoration: TextDecoration.lineThrough),
        children: children,
      ),
      'code' => TextSpan(text: node.textContent, style: _code),
      'a' => _link(node),
      'img' => TextSpan(text: node.attributes['alt'] ?? ''),
      'input' => TextSpan(
        text: node.attributes.containsKey('checked') ? '☑ ' : '☐ ',
      ),
      _ => TextSpan(children: children),
    };
  }

  // A span's recognizer only catches taps on its own text, so the label is
  // flattened into it.
  InlineSpan _link(md.Element link) {
    final label = _plain(link.textContent, widget.mentioned);
    final url = Uri.tryParse(link.attributes['href'] ?? '');
    if (url == null || !url.hasScheme) return TextSpan(text: label);
    return TextSpan(
      text: label,
      style: TextStyle(color: Theme.of(context).colorScheme.primary),
      recognizer: _taps.putIfAbsent(
        url,
        () => TapGestureRecognizer()
          ..onTap = () => openExternally(
            context,
            url,
            AppLocalizations.of(context).linkOpenFailed,
          ),
      ),
    );
  }
}

const _blockTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'blockquote',
  'ul',
  'ol',
  'pre',
  'hr',
  'table',
  'section',
  'div',
};

Iterable<md.Element> _descendants(md.Element element, String tag) sync* {
  for (final child in element.children ?? const <md.Node>[]) {
    if (child is! md.Element) continue;
    if (child.tag == tag) {
      yield child;
    } else {
      yield* _descendants(child, tag);
    }
  }
}

final _lineBreakTag = RegExp(r'<br\s*/?>', caseSensitive: false);
final _htmlTag = RegExp(r'</?[a-zA-Z][^>]*>');
// &amp; goes last, so "&amp;lt;" stays "&lt;".
const _entities = {
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&nbsp;': ' ',
  '&amp;': '&',
};

/// A soft line break is a space; HTML is dropped, but for its line breaks.
String _plain(String text, Map<String, Profile> mentioned) {
  var plain = shortReferences(
    text
        .replaceAll('\n', ' ')
        .replaceAll(_lineBreakTag, '\n')
        .replaceAll(_htmlTag, ''),
    mentioned,
  );
  for (final MapEntry(key: entity, value: character) in _entities.entries) {
    plain = plain.replaceAll(entity, character);
  }
  return plain;
}
