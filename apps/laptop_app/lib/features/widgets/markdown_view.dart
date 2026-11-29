import 'package:flutter/material.dart';

import 'package:laptop_app/core/themes/memories_tokens.dart';

enum MarkdownBlockKind { heading1, heading2, heading3, paragraph, bullet }

/// One block of the small markdown subset the legal pages use: `#`/`##`/`###` headings, `-`/`*`
/// bullets and paragraphs (consecutive lines joined). Anything else is shown as plain text.
class MarkdownBlock {
  const MarkdownBlock(this.kind, this.text);

  final MarkdownBlockKind kind;
  final String text;

  static final _heading = RegExp(r'^(#{1,3})\s+(.*)$');
  static final _bullet = RegExp(r'^[-*]\s+(.*)$');

  static List<MarkdownBlock> parse(String source) {
    final blocks = <MarkdownBlock>[];
    final paragraph = <String>[];
    void flush() {
      if (paragraph.isEmpty) return;
      blocks.add(
        MarkdownBlock(MarkdownBlockKind.paragraph, paragraph.join(' ')),
      );
      paragraph.clear();
    }

    for (final raw in source.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) {
        flush();
        continue;
      }
      if (_heading.firstMatch(line) case final match?) {
        flush();
        blocks.add(
          MarkdownBlock(switch (match[1]!.length) {
            1 => MarkdownBlockKind.heading1,
            2 => MarkdownBlockKind.heading2,
            _ => MarkdownBlockKind.heading3,
          }, match[2]!.trim()),
        );
      } else if (_bullet.firstMatch(line) case final match?) {
        flush();
        blocks.add(MarkdownBlock(MarkdownBlockKind.bullet, match[1]!.trim()));
      } else {
        paragraph.add(line);
      }
    }
    flush();
    return blocks;
  }
}

/// Renders [source] as selectable, scrollable text.
class MarkdownView extends StatelessWidget {
  const MarkdownView({super.key, required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final blocks = MarkdownBlock.parse(source);
    return SelectionArea(
      child: ListView.builder(
        padding: EdgeInsetsDirectional.all(tokens.pageDesktop),
        itemCount: blocks.length,
        itemBuilder: (context, index) {
          final block = blocks[index];
          final Widget child = switch (block.kind) {
            MarkdownBlockKind.heading1 => Text(
              block.text,
              style: text.headlineSmall,
            ),
            MarkdownBlockKind.heading2 => Text(
              block.text,
              style: text.titleLarge,
            ),
            MarkdownBlockKind.heading3 => Text(
              block.text,
              style: text.titleMedium,
            ),
            MarkdownBlockKind.paragraph => Text(
              block.text,
              style: text.bodyLarge,
            ),
            MarkdownBlockKind.bullet => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•', style: text.bodyLarge),
                SizedBox(width: tokens.iconLabelGap),
                Expanded(child: Text(block.text, style: text.bodyLarge)),
              ],
            ),
          };
          return Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: tokens.contentMaxWidth * 0.7,
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  bottom: block.kind == MarkdownBlockKind.bullet
                      ? tokens.spacingXs
                      : tokens.contentGap,
                ),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}
