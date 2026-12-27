import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('jianzhang-backup-test-');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  LedgerEntry makeEntry({
    required DateTime at,
    required int cents,
    required EntryDirection direction,
    required String merchant,
  }) {
    return LedgerEntry(
      occurredAt: at,
      direction: direction,
      amountCents: cents,
      category: direction == EntryDirection.income ? '工资' : '餐饮',
      account: '微信',
      merchant: merchant,
      createdAt: at,
      updatedAt: at,
    );
  }

  test('backupTo 与 restoreFrom 完整恢复账目和设置并保留指定键', () {
    final backupPath = p.join(tempDir.path, 'backup.sqlite');
    final source = LedgerStore.inMemory();
    try {
      source.insert(
        makeEntry(
          at: DateTime(2026, 11, 1, 9),
          cents: 800000,
          direction: EntryDirection.income,
          merchant: '工资',
        ),
      );
      source.insert(
        makeEntry(
          at: DateTime(2026, 11, 5, 12),
          cents: 3200,
          direction: EntryDirection.expense,
          merchant: '午饭',
        ),
      );
      source.insert(
        makeEntry(
          at: DateTime(2026, 12, 10, 18),
          cents: 5600,
          direction: EntryDirection.expense,
          merchant: '晚饭',
        ),
      );
      source.writeSetting('savings.monthGoalCents', '250000');
      source.writeSetting('savings.slogan', '存钱旅行');
      source.writeSetting('privacy.amountsHidden', '0');

      source.backupTo(backupPath);
    } finally {
      source.close();
    }

    final info = LedgerStore.inspectBackup(backupPath);
    expect(info.entryCount, 3);
    expect(info.hasSettings, isTrue);
    expect(info.first, DateTime(2026, 11, 1, 9));
    expect(info.last, DateTime(2026, 12, 10, 18));

    final target = LedgerStore.inMemory();
    try {
      target.insert(
        makeEntry(
          at: DateTime(2026, 12, 1, 8),
          cents: 1000,
          direction: EntryDirection.expense,
          merchant: '旧记录1',
        ),
      );
      target.insert(
        makeEntry(
          at: DateTime(2026, 12, 2, 8),
          cents: 2000,
          direction: EntryDirection.expense,
          merchant: '旧记录2',
        ),
      );
      target.writeSetting('privacy.amountsHidden', '1');
      target.writeSetting('savings.monthGoalCents', '99999');

      target.restoreFrom(
        backupPath,
        keepSettingKeys: const {'privacy.amountsHidden'},
      );

      expect(target.totalCount(), 3);
      expect(
        target.allEntries().map((e) => e.merchant).toList(),
        ['工资', '午饭', '晚饭'],
      );
      expect(target.readSetting('savings.monthGoalCents'), '250000');
      expect(target.readSetting('savings.slogan'), '存钱旅行');
      expect(target.readSetting('privacy.amountsHidden'), '1');
    } finally {
      target.close();
    }
  });

  test('inspectBackup 遇到无效文件抛出 FormatException', () {
    final garbagePath = p.join(tempDir.path, 'not-a-db.txt');
    File(garbagePath).writeAsStringSync('这不是一个 sqlite 数据库');

    expect(
      () => LedgerStore.inspectBackup(garbagePath),
      throwsA(isA<FormatException>()),
    );
  });

  test('恢复后 reloadAfterRestore 同步内存中的设置', () {
    final backupPath = p.join(tempDir.path, 'controller-backup.sqlite');
    final source = LedgerStore.inMemory();
    try {
      source.insert(
        makeEntry(
          at: DateTime(2026, 12, 1, 10),
          cents: 4500,
          direction: EntryDirection.expense,
          merchant: '咖啡',
        ),
      );
      source.writeSetting('savings.monthGoalCents', '420000');
      source.backupTo(backupPath);
    } finally {
      source.close();
    }

    final target = LedgerStore.inMemory();
    final controller = LedgerController(target);
    try {
      controller.setMonthGoal(100000);
      controller.setAmountsHidden(true);

      target.restoreFrom(
        backupPath,
        keepSettingKeys: const {'privacy.amountsHidden'},
      );
      controller.reloadAfterRestore();

      expect(controller.monthGoalCents, 420000);
      expect(controller.amountsHidden, isTrue);
      expect(controller.totalCount, 1);
    } finally {
      controller.dispose();
    }
  });

  test('v3 备份完整保留周期规则与期次记录，并兼容无周期表的旧版备份', () {
    final v3Backup = p.join(tempDir.path, 'v3-backup.sqlite');
    final now = DateTime(2026, 12, 27, 12);
    final source = LedgerStore.inMemory();
    try {
      final entryId = source.insert(
        makeEntry(
          at: DateTime(2026, 12, 10, 9),
          cents: 2200,
          direction: EntryDirection.expense,
          merchant: '音乐会员',
        ),
      );
      final ruleId = source.insertRecurringRule(
        RecurringRule(
          title: '音乐会员',
          amountCents: 2200,
          category: '娱乐',
          account: '微信',
          frequency: RecurringFrequency.monthly,
          dayOfMonth: 10,
          startDate: DateTime(2026, 12, 10),
          active: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      source.upsertRecurringOccurrence(
        RecurringOccurrenceRecord(
          ruleId: ruleId,
          periodKey: '2026-12',
          dueDate: DateTime(2026, 12, 10),
          status: 'paid',
          entryId: entryId,
          updatedAt: now,
        ),
      );
      source.backupTo(v3Backup);
    } finally {
      source.close();
    }

    final info = LedgerStore.inspectBackup(v3Backup);
    expect(info.hasRecurring, isTrue);

    final target = LedgerStore.inMemory();
    final controller = LedgerController(target, now: now);
    try {
      target.restoreFrom(v3Backup);
      controller.reloadAfterRestore();
      expect(controller.recurringRules.length, 1);
      expect(controller.recurringRules.first.title, '音乐会员');
      expect(controller.recurringRecords.length, 1);
      expect(controller.recurringRecords.first.status, 'paid');

      // 再测试无 recurring_rules 表的旧版 v2 备份恢复
      final oldBackup = p.join(tempDir.path, 'legacy-v2.sqlite');
      final raw = sqlite3.open(oldBackup);
      try {
        raw.execute('''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            occurred_at TEXT NOT NULL,
            direction INTEGER NOT NULL,
            amount_cents INTEGER NOT NULL,
            category TEXT NOT NULL,
            account TEXT NOT NULL,
            merchant TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            source TEXT NOT NULL DEFAULT 'manual',
            external_id TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          );
        ''');
        raw.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);');
        raw.execute('PRAGMA user_version = 2;');
        raw.execute(
          'INSERT INTO entries (occurred_at, direction, amount_cents, category, '
          "account, merchant, created_at, updated_at) VALUES "
          "('2026-11-01T09:00:00.000', 0, 1500, '餐饮', '微信', '早餐', "
          "'2026-11-01T09:00:00.000', '2026-11-01T09:00:00.000');",
        );
      } finally {
        raw.close();
      }
      final oldInfo = LedgerStore.inspectBackup(oldBackup);
      expect(oldInfo.hasRecurring, isFalse);
      target.restoreFrom(oldBackup);
      controller.reloadAfterRestore();
      expect(controller.totalCount, 1);
      expect(controller.recurringRules, isEmpty);
      expect(controller.recurringRecords, isEmpty);
    } finally {
      controller.dispose();
    }
  });
}
