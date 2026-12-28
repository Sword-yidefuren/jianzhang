import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:gbk_codec/gbk_codec.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/ledger_entry.dart';
import 'categories.dart';
import 'xlsx_sheet.dart';

enum BillSource { wechat, alipay, own }

extension BillSourceX on BillSource {
  String get id => switch (this) {
    BillSource.wechat => 'wechat',
    BillSource.alipay => 'alipay',
    BillSource.own => 'jz-export',
  };
  String get label => switch (this) {
    BillSource.wechat => '微信支付',
    BillSource.alipay => '支付宝',
    BillSource.own => '简账导出',
  };
  String get account => switch (this) {
    BillSource.wechat => '微信',
    BillSource.alipay => '支付宝',
    BillSource.own => '',
  };
}

class BillImportException implements Exception {
  const BillImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BillParseResult {
  const BillParseResult({
    required this.fileName,
    required this.source,
    required this.entries,
    required this.totalRows,
    required this.skippedRows,
  });

  final String fileName;
  final BillSource source;
  final List<LedgerEntry> entries;
  final int totalRows;
  final int skippedRows;

  int get importableCount => entries.length;
  int get expenseCents => entries
      .where((entry) => entry.direction == EntryDirection.expense)
      .fold(0, (sum, entry) => sum + entry.amountCents);
  int get incomeCents => entries
      .where((entry) => entry.direction == EntryDirection.income)
      .fold(0, (sum, entry) => sum + entry.amountCents);
}

/// 解析官方账单导出的 CSV / XLSX，不联网、不落原文件。
class BillImporter {
  const BillImporter._();

  static BillParseResult parseBytes(
    Uint8List bytes, {
    required String fileName,
    DateTime? now,
  }) {
    if (bytes.isEmpty) {
      throw const BillImportException('文件是空的');
    }

    final isZip = bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    late final List<List<String>> rows;
    late final int headerRow;
    late final BillSource source;

    if (isZip) {
      try {
        rows = XlsxSheet.readFirstSheet(bytes);
      } on XlsxSheetException {
        throw const BillImportException(
          '这是压缩包，或不是有效的 Excel 文件；请解压出 CSV，或选择 .xlsx 账单',
        );
      }
      final probe = rows.take(60).map((row) => row.join(' ')).join('\n');
      source = _detectSource(probe, fileName: fileName);
      final found = _findHeaderRow(rows);
      if (found == null) {
        throw const BillImportException('找不到账单表头，请确认是微信/支付宝导出的 Excel');
      }
      headerRow = found;
    } else {
      final text = _decode(bytes);
      final ownHeader = _findOwnHeader(text);
      if (ownHeader != null) {
        return _parseOwnExport(
          text,
          ownHeader.lineIndex,
          fileName: fileName,
          now: now,
        );
      }
      source = _detectSource(text, fileName: fileName);
      final header = _findHeader(text);
      if (header == null) {
        throw const BillImportException('找不到账单表头，请确认是微信/支付宝导出的 CSV');
      }
      final lines = text.split(RegExp(r'\r?\n'));
      final section = lines.sublist(header.lineIndex).join('\n');
      rows = Csv(fieldDelimiter: ',', autoDetect: false, skipEmptyLines: true)
          .decode(section)
          .map((row) => row.map((cell) => cell.toString()).toList())
          .toList();
      headerRow = 0;
    }

    if (rows.length <= headerRow + 1) {
      throw const BillImportException('账单里没有可读取的交易行');
    }

    final headers = rows[headerRow]
        .map((cell) => _normalizeHeader(cell.toString()))
        .toList();
    final index = _ColumnIndex(headers, source);
    if (!index.isUsable) {
      throw BillImportException('账单缺少必要列：${index.missing.join('、')}');
    }

    final timestamp = now ?? DateTime.now();
    final entries = <LedgerEntry>[];
    final seenFallbackKeyCount = <String, int>{};
    var totalRows = 0;
    var skippedRows = 0;

    for (final row in rows.skip(headerRow + 1)) {
      final cells = row.map((cell) => cell.toString().trim()).toList();
      if (cells.length <= index.time) continue;
      final occurredAt = _parseOccurredAt(cells[index.time]);
      if (occurredAt == null) continue;
      totalRows++;

      final direction = _parseDirection(index.value(cells, index.direction));
      final amount = Money.tryParseToCents(index.value(cells, index.amount));
      if (direction == null || amount == null || amount <= 0) {
        skippedRows++;
        continue;
      }

      final status = index.value(cells, index.status);
      if (_isClosedStatus(status)) {
        skippedRows++;
        continue;
      }

      final merchant = index.value(cells, index.merchant);
      final product = index.value(cells, index.product);
      final type = index.value(cells, index.type);
      final remark = index.value(cells, index.remark);
      final externalRaw = index.value(cells, index.externalId);
      final String externalId;
      if (externalRaw.isNotEmpty) {
        externalId = externalRaw;
      } else {
        final baseKey = _fallbackExternalId(
          source,
          occurredAt,
          amount,
          merchant,
          product,
        );
        final count = (seenFallbackKeyCount[baseKey] ?? 0) + 1;
        seenFallbackKeyCount[baseKey] = count;
        externalId = count == 1 ? baseKey : '$baseKey#$count';
      }

      final category = classifyCategory(
        '$merchant $product $type $remark',
        direction,
      );
      final noteParts = <String>[
        if (product.isNotEmpty && product != '/') product,
        if (remark.isNotEmpty && remark != '/') remark,
      ];

      entries.add(
        LedgerEntry(
          occurredAt: occurredAt,
          direction: direction,
          amountCents: amount,
          category: category.name,
          account: source.account,
          merchant: merchant == '/' ? '' : merchant,
          note: noteParts.join(' · '),
          source: source.id,
          externalId: externalId,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
      );
    }

    return BillParseResult(
      fileName: fileName,
      source: source,
      entries: entries,
      totalRows: totalRows,
      skippedRows: skippedRows,
    );
  }

  static _HeaderLocation? _findOwnHeader(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      final normalized = _normalizeHeader(lines[i]);
      if (normalized.contains('日期') &&
          normalized.contains('类型') &&
          normalized.contains('分类') &&
          normalized.contains('金额') &&
          normalized.contains('账户') &&
          normalized.contains('来源')) {
        return _HeaderLocation(i);
      }
    }
    return null;
  }

  static BillParseResult _parseOwnExport(
    String text,
    int headerLine, {
    required String fileName,
    DateTime? now,
  }) {
    final lines = text.split(RegExp(r'\r?\n'));
    final section = lines.sublist(headerLine).join('\n');
    final rows =
        Csv(fieldDelimiter: ',', autoDetect: false, skipEmptyLines: true)
            .decode(section)
            .map((row) => row.map((cell) => cell.toString()).toList())
            .toList();
    if (rows.length < 2) {
      throw const BillImportException('文件里没有可读取的账目');
    }
    final headers = rows.first.map(_normalizeHeader).toList();
    final dateIndex = _findColumn(headers, ['日期']);
    final typeIndex = _findColumn(headers, ['类型']);
    final amountIndex = _findColumn(headers, ['金额(元)', '金额']);
    if (dateIndex < 0 || typeIndex < 0 || amountIndex < 0) {
      throw const BillImportException('简账导出文件缺少日期、类型或金额列');
    }
    final categoryIndex = _findColumn(headers, ['分类']);
    final accountIndex = _findColumn(headers, ['账户']);
    final merchantIndex = _findColumn(headers, ['商家']);
    final noteIndex = _findColumn(headers, ['备注']);
    final sourceIndex = _findColumn(headers, ['来源']);
    final externalIndex = _findColumn(headers, ['交易单号']);

    final timestamp = now ?? DateTime.now();
    final entries = <LedgerEntry>[];
    final seenKeyCount = <String, int>{};
    var totalRows = 0;
    var skippedRows = 0;
    for (final row in rows.skip(1)) {
      String cell(int index) =>
          index >= 0 && index < row.length ? row[index].trim() : '';
      final occurredAt = _parseOccurredAt(cell(dateIndex));
      if (occurredAt == null) continue;
      totalRows++;
      final direction = _parseDirection(cell(typeIndex));
      final amount = Money.tryParseToCents(cell(amountIndex));
      if (direction == null || amount == null || amount <= 0) {
        skippedRows++;
        continue;
      }
      final merchant = cell(merchantIndex);
      final note = cell(noteIndex);
      final categoryRaw = cell(categoryIndex);
      final category = _isCategory(categoryRaw, direction)
          ? categoryRaw
          : classifyCategory('$merchant $note', direction).name;
      final source = _ownSource(cell(sourceIndex));
      final sourceId = source == BillSource.own ? 'manual' : source.id;
      final externalRaw = cell(externalIndex);
      final String externalId;
      if (externalRaw.isNotEmpty) {
        externalId = externalRaw;
      } else {
        final baseKey =
            'jz:$sourceId:${occurredAt.toIso8601String()}:'
            '$amount:$merchant:$note';
        final count = (seenKeyCount[baseKey] ?? 0) + 1;
        seenKeyCount[baseKey] = count;
        externalId = count == 1 ? baseKey : '$baseKey#$count';
      }
      entries.add(
        LedgerEntry(
          occurredAt: occurredAt,
          direction: direction,
          amountCents: amount,
          category: category,
          account: cell(accountIndex).isEmpty ? '其他' : cell(accountIndex),
          merchant: merchant,
          note: note,
          source: sourceId,
          externalId: externalId,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
      );
    }
    return BillParseResult(
      fileName: fileName,
      source: BillSource.own,
      entries: entries,
      totalRows: totalRows,
      skippedRows: skippedRows,
    );
  }

  static bool _isCategory(String name, EntryDirection direction) {
    return allCategories.any(
      (category) => category.name == name && category.direction == direction,
    );
  }

  static BillSource _ownSource(String label) {
    if (label.contains('微信')) return BillSource.wechat;
    if (label.contains('支付宝')) return BillSource.alipay;
    return BillSource.own;
  }

  static int _findColumn(List<String> headers, List<String> names) {
    for (final name in names) {
      final index = headers.indexOf(name);
      if (index >= 0) return index;
    }
    return -1;
  }

  static String _decode(Uint8List bytes) {
    var data = bytes;
    if (data.length >= 3 &&
        data[0] == 0xEF &&
        data[1] == 0xBB &&
        data[2] == 0xBF) {
      data = data.sublist(3);
    }
    try {
      final text = utf8.decode(data);
      if (!text.contains('\uFFFD')) return text;
    } on FormatException {
      // 继续尝试 GBK。
    }
    try {
      final text = gbk_bytes.decode(data);
      if (text.contains('\uFFFD')) {
        throw const BillImportException('账单编码无法识别，请导出 CSV 后重试');
      }
      return text;
    } catch (_) {
      throw const BillImportException('账单编码无法识别，请导出 CSV 后重试');
    }
  }

  static BillSource _detectSource(String text, {String fileName = ''}) {
    final head = text.length > 4000 ? text.substring(0, 4000) : text;
    final haystack = '$fileName\n$head';
    final wechatScore = [
      '微信支付账单',
      '微信昵称',
      '微信支付',
      '商户单号',
    ].where(haystack.contains).length;
    final alipayScore = [
      '支付宝',
      '交易创建时间',
      '商家订单号',
      '交易订单号',
      '支付宝交易记录',
    ].where(haystack.contains).length;
    if (wechatScore == 0 && alipayScore == 0) {
      if (haystack.contains('交易单号')) return BillSource.wechat;
      if (haystack.contains('交易订单号') || haystack.contains('商家订单号')) {
        return BillSource.alipay;
      }
      if (haystack.contains('交易号')) return BillSource.alipay;
      throw const BillImportException('认不出这是微信还是支付宝的账单');
    }
    return wechatScore >= alipayScore ? BillSource.wechat : BillSource.alipay;
  }

  static _HeaderLocation? _findHeader(String text) {
    final lines = text.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      if (_isHeaderLine(_normalizeHeader(lines[i]))) {
        return _HeaderLocation(i);
      }
    }
    return null;
  }

  static int? _findHeaderRow(List<List<String>> rows) {
    for (var i = 0; i < rows.length; i++) {
      final normalized = rows[i].map(_normalizeHeader).join('|');
      if (_isHeaderLine(normalized)) return i;
    }
    return null;
  }

  static bool _isHeaderLine(String normalized) {
    final hasTime =
        normalized.contains('交易时间') ||
        normalized.contains('交易创建时间') ||
        normalized.contains('付款时间');
    final hasAmount = normalized.contains('金额(元)') || normalized.contains('金额');
    final hasDirection = normalized.contains('收/支');
    return hasTime && hasAmount && hasDirection;
  }

  static DateTime? _parseOccurredAt(String raw) {
    final parsed = parseBillDate(raw);
    if (parsed != null) return parsed;
    // 有些 Excel 把时间存成序列值，例如 45678.5。
    final serial = double.tryParse(raw);
    if (serial == null || serial < 20000 || serial > 80000) return null;
    final utc = DateTime.utc(
      1899,
      12,
      30,
    ).add(Duration(microseconds: (serial * 86400 * 1000000).round()));
    return DateTime(
      utc.year,
      utc.month,
      utc.day,
      utc.hour,
      utc.minute,
      utc.second,
      utc.millisecond,
      utc.microsecond,
    );
  }

  static String _normalizeHeader(String value) => value
      .replaceAll('\uFEFF', '')
      .replaceAll('（', '(')
      .replaceAll('）', ')')
      .replaceAll(' ', '')
      .replaceAll('\t', '')
      .trim();

  static EntryDirection? _parseDirection(String value) {
    if (value == '收入') return EntryDirection.income;
    if (value == '支出') return EntryDirection.expense;
    return null;
  }

  static bool _isClosedStatus(String status) =>
      status.contains('交易关闭') ||
      status.contains('已关闭') ||
      status.contains('等待付款') ||
      status.contains('待付款');

  static String _fallbackExternalId(
    BillSource source,
    DateTime time,
    int amount,
    String merchant,
    String product,
  ) => '${source.id}:${time.toIso8601String()}:$amount:$merchant:$product';
}

class _HeaderLocation {
  const _HeaderLocation(this.lineIndex);

  final int lineIndex;
}

class _ColumnIndex {
  _ColumnIndex(List<String> headers, BillSource source) {
    time = _find(headers, ['交易时间', '交易创建时间', '付款时间']);
    direction = _find(headers, ['收/支', '收支']);
    amount = _find(headers, ['金额(元)', '金额']);
    merchant = _find(headers, ['交易对方', '对方']);
    product = source == BillSource.wechat
        ? _find(headers, ['商品', '商品名称', '商品说明'])
        : _find(headers, ['商品名称', '商品说明', '商品']);
    externalId = source == BillSource.wechat
        ? _find(headers, ['交易单号', '交易订单号'])
        : _find(headers, ['交易订单号', '交易号']);
    status = _find(headers, ['当前状态', '交易状态']);
    type = _find(headers, ['交易类型', '交易分类', '类型']);
    remark = _find(headers, ['备注']);
  }

  late final int time;
  late final int direction;
  late final int amount;
  late final int merchant;
  late final int product;
  late final int externalId;
  late final int status;
  late final int type;
  late final int remark;

  bool get isUsable =>
      time >= 0 && direction >= 0 && amount >= 0 && externalId >= 0;

  List<String> get missing => [
    if (time < 0) '交易时间',
    if (direction < 0) '收/支',
    if (amount < 0) '金额',
    if (externalId < 0) '交易单号/交易订单号',
  ];

  String value(List<String> cells, int index) {
    if (index < 0 || index >= cells.length) return '';
    return cells[index].trim();
  }

  static int _find(List<String> headers, List<String> aliases) {
    for (final alias in aliases) {
      final index = headers.indexOf(alias);
      if (index >= 0) return index;
    }
    for (var i = 0; i < headers.length; i++) {
      if (aliases.any((alias) => headers[i].contains(alias))) return i;
    }
    return -1;
  }
}
