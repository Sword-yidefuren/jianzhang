import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/bill_importer.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/xlsx_sheet.dart';
import 'package:path/path.dart' as p;

Uint8List _buildMinimalXlsx({
  required String sheetTarget,
  required String sheetPath,
  required String sheetXml,
}) {
  final archive = Archive();
  void addText(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  addText(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
  );
  addText(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<Relationships>'
        '<Relationship Id="rId1" Target="$sheetTarget"/>'
        '</Relationships>',
  );
  addText(sheetPath, sheetXml);
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  test('#19 backupTo 覆盖时使用 .tmp 原子替换且不覆盖自身；restoreFrom 拒绝自恢复', () {
    final dir = Directory.systemTemp.createTempSync('jz_p2_backup_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final dbPath = p.join(dir.path, 'live.sqlite');
    final backupPath = p.join(dir.path, 'backup.sqlite');

    final store = LedgerStore.open(dbPath);
    addTearDown(store.close);
    final now = DateTime(2026, 12, 28, 10);
    store.insert(
      LedgerEntry(
        occurredAt: now,
        direction: EntryDirection.expense,
        amountCents: 1200,
        category: '餐饮',
        account: '微信',
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 禁止自备份与自恢复
    expect(() => store.backupTo(dbPath), throwsA(isA<FormatException>()));
    expect(() => store.restoreFrom(dbPath), throwsA(isA<FormatException>()));

    // 正常备份并二次覆盖（残留 .tmp 也会被先清理）
    File('$backupPath.tmp').writeAsStringSync('stale-tmp');
    store.backupTo(backupPath);
    expect(File('$backupPath.tmp').existsSync(), isFalse);
    expect(LedgerStore.inspectBackup(backupPath).entryCount, 1);

    store.insert(
      LedgerEntry(
        occurredAt: now,
        direction: EntryDirection.income,
        amountCents: 5000,
        category: '奖金',
        account: '银行卡',
        createdAt: now,
        updatedAt: now,
      ),
    );
    store.backupTo(backupPath);
    expect(File('$backupPath.tmp').existsSync(), isFalse);
    expect(LedgerStore.inspectBackup(backupPath).entryCount, 2);
  });

  test('#23 & #27 官方账单无单号同秒同额防碰撞且 Excel 序列日期按 UTC 计算转本地', () {
    final csv = [
      '微信支付账单明细',
      '交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号',
      '2026-12-28 12:00:00,商户消费,瑞幸,拿铁,支出,15.00,零钱,支付成功,',
      '2026-12-28 12:00:00,商户消费,瑞幸,拿铁,支出,15.00,零钱,支付成功,',
      '2026-12-28 12:00:00,商户消费,瑞幸,拿铁,支出,15.00,零钱,支付成功,',
      '45678.5,商户消费,测试,序列时间,支出,10.00,零钱,支付成功,WX-SERIAL-1',
    ].join('\n');
    final parsed = BillImporter.parseBytes(
      Uint8List.fromList(utf8.encode(csv)),
      fileName: 'wechat.csv',
    );
    expect(parsed.entries.length, 4);
    final ids = parsed.entries.map((e) => e.externalId).toList();
    expect(ids.toSet().length, 4);
    expect(ids[0]!.endsWith('#2'), isFalse);
    expect(ids[1]!.endsWith('#2'), isTrue);
    expect(ids[2]!.endsWith('#3'), isTrue);
    expect(ids[3], 'WX-SERIAL-1');

    // Excel 序列值 45678.5 = 2025-01-21 12:00:00
    expect(parsed.entries[3].occurredAt, DateTime(2025, 1, 21, 12, 0, 0));
  });

  test('#27 XlsxSheet 兼容含 xl/ 前缀目标路径并跳过超过 256 列的畸形单元格', () {
    final bytes = _buildMinimalXlsx(
      sheetTarget: 'xl/worksheets/sheet2.xml',
      sheetPath: 'xl/worksheets/sheet2.xml',
      sheetXml:
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<worksheet><sheetData><row r="1">'
          '<c r="A1" t="inlineStr"><is><t>ok</t></is></c>'
          '<c r="ZZZZZ1" t="inlineStr"><is><t>bomb</t></is></c>'
          '</row></sheetData></worksheet>',
    );
    final rows = XlsxSheet.readFirstSheet(bytes);
    expect(rows, [
      ['ok'],
    ]);
  });
}
