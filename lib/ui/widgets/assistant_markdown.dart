import 'package:flutter/material.dart';

import '../theme.dart';

/// 零依赖轻量 Markdown 渲染组件：贴合简账纸墨配色，适合手机聊天气泡阅读。
class AssistantMarkdown extends StatelessWidget {
  const AssistantMarkdown({
    super.key,
    required this.data,
    this.textColor,
    this.fontSize = 14,
  });

  final String data;
  final Color? textColor;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final baseColor = textColor ?? AppColors.ink;
    final baseStyle = TextStyle(
      fontSize: fontSize,
      color: baseColor,
      height: 1.52,
    );
    final blocks = _parseBlocks(data);
    if (blocks.isEmpty) {
      return Text(data, style: baseStyle);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: blocks[i].gapBefore),
          _buildBlock(blocks[i], baseStyle),
        ],
      ],
    );
  }

  Widget _buildBlock(_MdBlock block, TextStyle baseStyle) {
    switch (block) {
      case _MdHeading(:final level, :final text):
        final headingSize = switch (level) {
          1 => fontSize + 2.5,
          2 => fontSize + 1.5,
          3 => fontSize + 0.5,
          _ => fontSize,
        };
        final style = baseStyle.copyWith(
          fontSize: headingSize,
          fontWeight: FontWeight.w700,
          height: 1.38,
        );
        return Text.rich(TextSpan(children: parseInlineSpans(text, style)));

      case _MdRule():
        return Divider(height: 12, thickness: 1, color: AppColors.line);

      case _MdCodeBlock(:final code):
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.paperDeep,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              code,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: (fontSize - 1.5).clamp(11.0, 14.0),
                color: baseStyle.color,
                height: 1.48,
              ),
            ),
          ),
        );

      case _MdQuote(:final text):
        final quoteStyle = baseStyle.copyWith(
          color: AppColors.muted,
          fontSize: (fontSize - 0.5).clamp(11.5, 16.0),
          height: 1.48,
        );
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            color: AppColors.paperDeep.withValues(alpha: 0.65),
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(8),
            ),
            border: Border(
              left: BorderSide(
                color: AppColors.accent.withValues(alpha: 0.55),
                width: 3,
              ),
            ),
          ),
          child: Text.rich(
            TextSpan(children: parseInlineSpans(text, quoteStyle)),
          ),
        );

      case _MdTable(:final headers, :final rows):
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: BorderSide(color: AppColors.line),
                verticalInside: BorderSide(color: AppColors.line),
              ),
              children: [
                TableRow(
                  decoration: BoxDecoration(color: AppColors.paperDeep),
                  children: [
                    for (var c = 0; c < headers.length; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: parseInlineSpans(
                              headers[c],
                              baseStyle.copyWith(
                                fontSize: (fontSize - 1).clamp(11.5, 14.0),
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                for (final row in rows)
                  TableRow(
                    children: [
                      for (var c = 0; c < headers.length; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6.5,
                          ),
                          child: Text.rich(
                            TextSpan(
                              children: parseInlineSpans(
                                c < row.length ? row[c] : '',
                                baseStyle.copyWith(
                                  fontSize: (fontSize - 1).clamp(11.5, 14.0),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );

      case _MdListItem(:final ordered, :final marker, :final indent, :final text):
        final leftPad = indent > 0 ? (indent * 8.0).clamp(0.0, 24.0) : 0.0;
        return Padding(
          padding: EdgeInsets.only(left: leftPad),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ordered)
                Padding(
                  padding: const EdgeInsets.only(right: 6, top: 0.5),
                  child: Text(
                    '$marker.',
                    style: baseStyle.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              else
                Container(
                  width: 5,
                  height: 5,
                  margin: EdgeInsets.only(
                    top: fontSize * 0.58,
                    right: 8,
                    left: 2,
                  ),
                  decoration: BoxDecoration(
                    color: indent > 0 ? AppColors.muted : AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              Expanded(
                child: Text.rich(
                  TextSpan(children: parseInlineSpans(text, baseStyle)),
                ),
              ),
            ],
          ),
        );

      case _MdParagraph(:final text):
        return Text.rich(
          TextSpan(children: parseInlineSpans(text, baseStyle)),
        );
    }
  }

  /// 解析行内 Markdown 样式（加粗、斜体、删除线、行内代码、链接）。
  static List<InlineSpan> parseInlineSpans(String text, TextStyle base) {
    final spans = <InlineSpan>[];
    final buf = StringBuffer();
    var i = 0;

    void flush() {
      if (buf.isNotEmpty) {
        spans.add(TextSpan(text: buf.toString(), style: base));
        buf.clear();
      }
    }

    while (i < text.length) {
      // 行内代码 `...`
      if (text[i] == '`') {
        final end = text.indexOf('`', i + 1);
        if (end > i + 1) {
          flush();
          final code = text.substring(i + 1, end);
          spans.add(
            TextSpan(
              text: code,
              style: base.copyWith(
                fontFamily: 'monospace',
                fontSize: ((base.fontSize ?? 14) - 1).clamp(11.0, 15.0),
                backgroundColor: AppColors.paperDeep,
                color: AppColors.ink,
              ),
            ),
          );
          i = end + 1;
          continue;
        }
      }

      // 链接 [label](url)
      if (text[i] == '[') {
        final closeBracket = text.indexOf(']', i + 1);
        if (closeBracket > i + 1 &&
            closeBracket + 1 < text.length &&
            text[closeBracket + 1] == '(') {
          final closeParen = text.indexOf(')', closeBracket + 2);
          if (closeParen > closeBracket + 2) {
            flush();
            final label = text.substring(i + 1, closeBracket);
            spans.add(
              TextSpan(
                text: label,
                style: base.copyWith(
                  color: AppColors.accent,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.accent.withValues(alpha: 0.45),
                ),
              ),
            );
            i = closeParen + 1;
            continue;
          }
        }
      }

      // 加粗 **...** 或 __...__
      if ((text.startsWith('**', i) || text.startsWith('__', i))) {
        final delim = text.substring(i, i + 2);
        final end = text.indexOf(delim, i + 2);
        if (end > i + 2) {
          flush();
          final inner = text.substring(i + 2, end);
          spans.addAll(
            parseInlineSpans(inner, base.copyWith(fontWeight: FontWeight.w700)),
          );
          i = end + 2;
          continue;
        }
      }

      // 删除线 ~~...~~
      if (text.startsWith('~~', i)) {
        final end = text.indexOf('~~', i + 2);
        if (end > i + 2) {
          flush();
          final inner = text.substring(i + 2, end);
          spans.addAll(
            parseInlineSpans(
              inner,
              base.copyWith(decoration: TextDecoration.lineThrough),
            ),
          );
          i = end + 2;
          continue;
        }
      }

      // 斜体 *...*（避免把单独的乘号 2 * 3 误判成斜体）
      if (text[i] == '*' &&
          i + 1 < text.length &&
          text[i + 1] != ' ' &&
          text[i + 1] != '*') {
        final end = text.indexOf('*', i + 1);
        if (end > i + 1 && text[end - 1] != ' ') {
          flush();
          final inner = text.substring(i + 1, end);
          spans.addAll(
            parseInlineSpans(
              inner,
              base.copyWith(fontStyle: FontStyle.italic),
            ),
          );
          i = end + 1;
          continue;
        }
      }

      buf.write(text[i]);
      i++;
    }

    flush();
    return spans;
  }

  static List<_MdBlock> _parseBlocks(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final blocks = <_MdBlock>[];
    final paragraph = <String>[];

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(_MdParagraph(paragraph.join('\n')));
      paragraph.clear();
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        flushParagraph();
        i++;
        continue;
      }

      // 代码围栏 ```
      if (trimmed.startsWith('```')) {
        flushParagraph();
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        blocks.add(_MdCodeBlock(codeLines.join('\n')));
        continue;
      }

      // 分割线 --- / *** / ___
      if (RegExp(r'^(?:-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(const _MdRule());
        i++;
        continue;
      }

      // 标题 # ~ ####
      final headingMatch = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        flushParagraph();
        blocks.add(
          _MdHeading(
            level: headingMatch.group(1)!.length,
            text: headingMatch.group(2)!.trim(),
          ),
        );
        i++;
        continue;
      }

      // 表格：当前行含 | 且下一行为 | --- | 分隔行
      if (i + 1 < lines.length &&
          _looksLikeTableRow(trimmed) &&
          _isTableSeparator(lines[i + 1].trim())) {
        flushParagraph();
        final headers = _splitTableRow(trimmed);
        final rows = <List<String>>[];
        i += 2;
        while (i < lines.length && _looksLikeTableRow(lines[i].trim())) {
          rows.add(_splitTableRow(lines[i].trim()));
          i++;
        }
        blocks.add(_MdTable(headers: headers, rows: rows));
        continue;
      }

      // 引用块 > ...
      if (trimmed.startsWith('>')) {
        flushParagraph();
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          final qLine = lines[i].trim().substring(1).trimLeft();
          quoteLines.add(qLine);
          i++;
        }
        blocks.add(_MdQuote(quoteLines.join('\n')));
        continue;
      }

      // 无序列表 - / * / •
      final ulMatch = RegExp(r'^(\s*)[-*•]\s+(.+)$').firstMatch(line);
      if (ulMatch != null) {
        flushParagraph();
        final indent = ulMatch.group(1)!.length ~/ 2;
        blocks.add(
          _MdListItem(
            ordered: false,
            marker: '•',
            indent: indent,
            text: ulMatch.group(2)!.trim(),
          ),
        );
        i++;
        continue;
      }

      // 有序列表 1. / 2.
      final olMatch = RegExp(r'^(\s*)(\d+)\.\s+(.+)$').firstMatch(line);
      if (olMatch != null) {
        flushParagraph();
        final indent = olMatch.group(1)!.length ~/ 2;
        blocks.add(
          _MdListItem(
            ordered: true,
            marker: olMatch.group(2)!,
            indent: indent,
            text: olMatch.group(3)!.trim(),
          ),
        );
        i++;
        continue;
      }

      paragraph.add(trimmed);
      i++;
    }

    flushParagraph();
    return blocks;
  }

  static bool _looksLikeTableRow(String trimmed) =>
      trimmed.contains('|') && trimmed.replaceAll('|', '').trim().isNotEmpty;

  static bool _isTableSeparator(String trimmed) {
    if (!trimmed.contains('|')) return false;
    final cells = _splitTableRow(trimmed);
    if (cells.isEmpty) return false;
    return cells.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c.trim()));
  }

  static List<String> _splitTableRow(String trimmed) {
    var inner = trimmed;
    if (inner.startsWith('|')) inner = inner.substring(1);
    if (inner.endsWith('|')) inner = inner.substring(0, inner.length - 1);
    return inner.split('|').map((c) => c.trim()).toList();
  }
}

sealed class _MdBlock {
  const _MdBlock();
  double get gapBefore;
}

class _MdHeading extends _MdBlock {
  const _MdHeading({required this.level, required this.text});
  final int level;
  final String text;
  @override
  double get gapBefore => 9;
}

class _MdRule extends _MdBlock {
  const _MdRule();
  @override
  double get gapBefore => 6;
}

class _MdCodeBlock extends _MdBlock {
  const _MdCodeBlock(this.code);
  final String code;
  @override
  double get gapBefore => 8;
}

class _MdQuote extends _MdBlock {
  const _MdQuote(this.text);
  final String text;
  @override
  double get gapBefore => 8;
}

class _MdTable extends _MdBlock {
  const _MdTable({required this.headers, required this.rows});
  final List<String> headers;
  final List<List<String>> rows;
  @override
  double get gapBefore => 8;
}

class _MdListItem extends _MdBlock {
  const _MdListItem({
    required this.ordered,
    required this.marker,
    required this.indent,
    required this.text,
  });
  final bool ordered;
  final String marker;
  final int indent;
  final String text;
  @override
  double get gapBefore => 4.5;
}

class _MdParagraph extends _MdBlock {
  const _MdParagraph(this.text);
  final String text;
  @override
  double get gapBefore => 7;
}
