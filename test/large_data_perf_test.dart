import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/core/money.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/bill_importer.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

LedgerEntry _makeEntry({
  required DateTime occurredAt,
  required EntryDirection direction,
  required int amountCents,
  String category = '餐饮',
  String account = '微信',
  String merchant = '测试商家',
  String note = '',
  String source = 'manual',
  String? externalId,
}) {
  return LedgerEntry(
    occurredAt: occurredAt,
    direction: direction,
    amountCents: amountCents,
    category: category,
    account: account,
    merchant: merchant,
    note: note,
    source: source,
    externalId: externalId,
    createdAt: occurredAt,
    updatedAt: occurredAt,
  );
}

void main() {
  test('Money.tryParseToCents 溢出防护与边界值', () {
    expect(Money.tryParseToCents('0'), 0);
    expect(Money.tryParseToCents('0.05'), 5);
    expect(Money.tryParseToCents('00000000001.5'), 150);
    expect(Money.tryParseToCents('1000000000'), Money.maxCents);
    expect(Money.tryParseToCents('1000000000.00'), Money.maxCents);
    expect(Money.tryParseToCents('1000000000.01'), isNull);
    expect(Money.tryParseToCents('1000000001'), isNull);
    expect(Money.tryParseToCents('9999999999'), isNull);
    expect(Money.tryParseToCents('99999999999999999999999'), isNull);
    expect(Money.tryParseToCents('1,000,000,000元'), Money.maxCents);
    expect(Money.tryParseToCents('1,000,000,001元'), isNull);
  });

  test('已有 user_version=3 数据库打开时自动补建复合索引且不升版本', () {
    final tempDir = Directory.systemTemp.createTempSync('jz_idx_test_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final dbPath = p.join(tempDir.path, 'legacy_v3.db');

    final legacyDb = sqlite3.open(dbPath);
    legacyDb.execute('''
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
    legacyDb.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');
    legacyDb.execute('''
      CREATE TABLE recurring_rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount_cents INTEGER NOT NULL,
        category TEXT NOT NULL,
        account TEXT NOT NULL,
        frequency TEXT NOT NULL,
        day_of_month INTEGER NOT NULL,
        month_of_year INTEGER,
        start_date TEXT NOT NULL,
        end_date TEXT,
        active INTEGER NOT NULL DEFAULT 1,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');
    legacyDb.execute('''
      CREATE TABLE recurring_occurrences (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        rule_id INTEGER NOT NULL,
        period_key TEXT NOT NULL,
        due_date TEXT NOT NULL,
        status TEXT NOT NULL,
        entry_id INTEGER,
        updated_at TEXT NOT NULL,
        UNIQUE(rule_id, period_key)
      );
    ''');
    legacyDb.execute('PRAGMA user_version = 3;');
    legacyDb.close();

    final store = LedgerStore.open(dbPath);
    store.close();

    final verifyDb = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    addTearDown(verifyDb.close);
    final version = verifyDb.select('PRAGMA user_version;').first.columnAt(0);
    expect(version, 3);
    final indexes = verifyDb
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_entries_occurred_dir';",
        )
        .map((row) => row['name'] as String)
        .toList();
    expect(indexes, ['idx_entries_occurred_dir']);
  });

  test('entriesInRange 左闭右开边界、方向与来源过滤', () {
    final store = LedgerStore.inMemory();
    addTearDown(store.close);

    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 5, 9, 23, 59, 59),
        direction: EntryDirection.expense,
        amountCents: 100,
      ),
    );
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 5, 10, 0, 0, 0),
        direction: EntryDirection.expense,
        amountCents: 200,
        source: 'manual',
      ),
    );
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 5, 10, 12, 0, 0),
        direction: EntryDirection.income,
        amountCents: 300,
        source: 'recurring',
      ),
    );
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 5, 11, 23, 59, 59),
        direction: EntryDirection.expense,
        amountCents: 400,
        source: 'wechat',
        externalId: 'wx-1',
      ),
    );
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 5, 12, 0, 0, 0),
        direction: EntryDirection.expense,
        amountCents: 500,
      ),
    );

    final allInRange = store.entriesInRange(
      DateTime(2026, 5, 10, 18),
      DateTime(2026, 5, 11, 6),
    );
    expect(allInRange.map((e) => e.amountCents).toList(), [200, 300, 400]);

    final expenseOnly = store.entriesInRange(
      DateTime(2026, 5, 10),
      DateTime(2026, 5, 11),
      direction: EntryDirection.expense,
      sources: const ['manual', 'recurring'],
    );
    expect(expenseOnly.map((e) => e.amountCents).toList(), [200]);

    final emptySources = store.entriesInRange(
      DateTime(2026, 5, 10),
      DateTime(2026, 5, 11),
      sources: const [],
    );
    expect(emptySources, isEmpty);
  });

  test('insertImported 使用 INSERT OR IGNORE 准确统计新增、重复并跳过空单号', () {
    final store = LedgerStore.inMemory();
    addTearDown(store.close);

    final baseTime = DateTime(2026, 6, 1, 10);
    final first = store.insertImported([
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 1500,
        source: 'wechat',
        externalId: 'tx-1',
      ),
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 2000,
        source: 'wechat',
        externalId: 'tx-1', // 同批重复
      ),
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 3000,
        source: 'wechat',
        externalId: 'tx-2',
      ),
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 4000,
        source: 'wechat',
        externalId: '   ', // 空单号应跳过
      ),
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 5000,
        source: 'wechat',
        externalId: null, // null 单号应跳过
      ),
    ], 'wechat');

    expect(first.inserted, 2);
    expect(first.duplicates, 1);
    expect(store.totalCount(), 2);

    final second = store.insertImported([
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 1500,
        source: 'wechat',
        externalId: 'tx-1',
      ),
      _makeEntry(
        occurredAt: baseTime,
        direction: EntryDirection.expense,
        amountCents: 6000,
        source: 'wechat',
        externalId: 'tx-3',
      ),
    ], 'wechat');

    expect(second.inserted, 1);
    expect(second.duplicates, 1);
    expect(store.totalCount(), 3);
  });

  test('5,000 笔数据下月度汇总、极值聚合与 O(N+M) 防重匹配正确且高效', () {
    final store = LedgerStore.inMemory();
    final year = 2026;
    final expectedExp = List<int>.filled(12, 0);
    final expectedInc = List<int>.filled(12, 0);
    int? expectedMaxExp;
    final expectedActiveExpDays = <String>{};
    final expectedMonth3Max = <int>[];
    final expectedMonth3ActiveDays = <int>{};

    final batch = <LedgerEntry>[];
    for (var i = 0; i < 5000; i++) {
      final month = (i % 12) + 1;
      final day = (i % 28) + 1;
      final isIncome = i % 10 == 0;
      final direction = isIncome
          ? EntryDirection.income
          : EntryDirection.expense;
      final amount = 100 + (i % 199) * 10;
      final occurredAt = DateTime(year, month, day, i % 24, i % 60);
      if (isIncome) {
        expectedInc[month - 1] += amount;
      } else {
        expectedExp[month - 1] += amount;
        if (expectedMaxExp == null || amount > expectedMaxExp) {
          expectedMaxExp = amount;
        }
        expectedActiveExpDays.add('$month-$day');
        if (month == 3) {
          expectedMonth3Max.add(amount);
          expectedMonth3ActiveDays.add(day);
        }
      }
      batch.add(
        _makeEntry(
          occurredAt: occurredAt,
          direction: direction,
          amountCents: amount,
          account: i % 3 == 0 ? '其他' : '微信',
          source: 'manual',
          externalId: 'seed-$i',
        ),
      );
    }
    store.insertImported(batch, 'manual');
    // 添加一条无干扰的 2025 年数据确认年度边界过滤
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2025, 12, 31, 23, 59),
        direction: EntryDirection.expense,
        amountCents: 9999999,
      ),
    );

    final aggWatch = Stopwatch()..start();
    final monthly = store.monthlyTotalsForYear(year);
    final yearExtremes = store.periodExtremesForYear(
      year,
      EntryDirection.expense,
    );
    final month3Extremes = store.periodExtremesForMonth(
      DateTime(year, 3),
      EntryDirection.expense,
    );
    aggWatch.stop();

    expect(monthly.length, 12);
    for (var m = 0; m < 12; m++) {
      expect(monthly[m].month, DateTime(year, m + 1));
      expect(monthly[m].expenseCents, expectedExp[m]);
      expect(monthly[m].incomeCents, expectedInc[m]);
    }
    expect(yearExtremes.biggestCents, expectedMaxExp);
    expect(yearExtremes.activeDays, expectedActiveExpDays.length);
    expect(
      month3Extremes.biggestCents,
      expectedMonth3Max.reduce((a, b) => a > b ? a : b),
    );
    expect(month3Extremes.activeDays, expectedMonth3ActiveDays.length);

    final emptyExtremes = store.periodExtremesForYear(
      2019,
      EntryDirection.expense,
    );
    expect(emptyExtremes.biggestCents, isNull);
    expect(emptyExtremes.activeDays, 0);
    expect(aggWatch.elapsedMilliseconds, lessThan(2000));

    final controller = LedgerController(store, now: DateTime(year, 6, 15));
    addTearDown(controller.dispose);

    // 构造 1,000 笔待导入微信账单：部分命中已有手记，部分为同批重复，部分为全新
    final imported = <LedgerEntry>[];
    for (var i = 0; i < 1000; i++) {
      final month = (i % 12) + 1;
      final day = (i % 28) + 1;
      final amount = 100 + (i % 199) * 10;
      imported.add(
        _makeEntry(
          occurredAt: DateTime(year, month, day, 12),
          direction: i % 10 == 0
              ? EntryDirection.income
              : EntryDirection.expense,
          amountCents: amount,
          account: '微信',
          source: 'wechat',
          externalId: 'wx-perf-${i == 999 ? 0 : i}', // 最后一条与第 0 条重复
        ),
      );
    }
    final parseResult = BillParseResult(
      fileName: 'perf.csv',
      source: BillSource.wechat,
      entries: imported,
      totalRows: imported.length,
      skippedRows: 0,
    );

    final planWatch = Stopwatch()..start();
    final plan = controller.buildImportPlan([parseResult]);
    planWatch.stop();

    expect(plan.duplicateCount, 1);
    expect(
      plan.entries.length + plan.possibleDuplicates.length + plan.duplicateCount,
      1000,
    );
    expect(plan.possibleDuplicates, isNotEmpty);
    // 确保 1 对 1 匹配，不复用同一条 manual id
    final matchedIds = plan.possibleDuplicates
        .map((p) => p.existing.id!)
        .toSet();
    expect(matchedIds.length, plan.possibleDuplicates.length);
    expect(planWatch.elapsedMilliseconds, lessThan(3000));
  });

  test('buildImportPlan 保持同日优先、精确账户优先的 1 对 1 贪心匹配', () {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 7, 10));
    addTearDown(controller.dispose);

    final prevOtherId = controller.addManual(
      occurredAt: DateTime(2026, 7, 9, 12),
      direction: EntryDirection.expense,
      amountCents: 2500,
      category: '餐饮',
      account: '其他',
    );
    final sameDayOtherId = controller.addManual(
      occurredAt: DateTime(2026, 7, 10, 9),
      direction: EntryDirection.expense,
      amountCents: 2500,
      category: '餐饮',
      account: '其他',
    );
    final sameDayExactId = controller.addManual(
      occurredAt: DateTime(2026, 7, 10, 18),
      direction: EntryDirection.expense,
      amountCents: 2500,
      category: '餐饮',
      account: '微信',
    );

    final result = BillParseResult(
      fileName: 'tie.csv',
      source: BillSource.wechat,
      entries: [
        _makeEntry(
          occurredAt: DateTime(2026, 7, 10, 10),
          direction: EntryDirection.expense,
          amountCents: 2500,
          account: '微信',
          source: 'wechat',
          externalId: 'w-1',
        ),
        _makeEntry(
          occurredAt: DateTime(2026, 7, 10, 11),
          direction: EntryDirection.expense,
          amountCents: 2500,
          account: '微信',
          source: 'wechat',
          externalId: 'w-2',
        ),
        _makeEntry(
          occurredAt: DateTime(2026, 7, 10, 12),
          direction: EntryDirection.expense,
          amountCents: 2500,
          account: '微信',
          source: 'wechat',
          externalId: 'w-3',
        ),
        _makeEntry(
          occurredAt: DateTime(2026, 7, 10, 13),
          direction: EntryDirection.expense,
          amountCents: 2500,
          account: '微信',
          source: 'wechat',
          externalId: 'w-4',
        ),
      ],
      totalRows: 4,
      skippedRows: 0,
    );

    final plan = controller.buildImportPlan([result]);
    expect(plan.possibleDuplicates.length, 3);
    expect(plan.possibleDuplicates[0].existing.id, sameDayExactId);
    expect(plan.possibleDuplicates[1].existing.id, sameDayOtherId);
    expect(plan.possibleDuplicates[2].existing.id, prevOtherId);
    expect(plan.entries.length, 1);
    expect(plan.entries.first.externalId, 'w-4');
  });

  test('同日核对总资产保存精确时刻，补记早间账单不重复扣减，且大额整数四舍五入精确', () {
    final store = LedgerStore.inMemory();
    final now = DateTime.now();
    final controller = LedgerController(store, now: now);

    final earlyMorning = DateTime(now.year, now.month, now.day, 0, 0, 1);
    // 只有当当前时间晚于 00:00:01 时才做同日早间对比
    if (now.isAfter(earlyMorning)) {
      controller.setTotalAssets(1000000);
      expect(store.readSetting('assets.anchorAt'), isNotEmpty);

      // 核对后补记同日早间支出，不应从总资产重复扣减
      controller.addManual(
        occurredAt: earlyMorning,
        direction: EntryDirection.expense,
        amountCents: 12300,
        category: '餐饮',
        account: '微信',
      );
      expect(controller.assetsDeltaCents, 0);
      expect(controller.totalAssetsCents, 1000000);

      // 重建控制器仍从 assets.anchorAt 读取精确时刻
      final restored = LedgerController(store, now: now);
      expect(restored.assetsDeltaCents, 0);
      expect(restored.totalAssetsCents, 1000000);
    }

    // 核对后新发生（时间严格晚于锚点）的支出正常扣减
    final future = now.add(const Duration(minutes: 5));
    controller.addManual(
      occurredAt: future,
      direction: EntryDirection.expense,
      amountCents: 5000,
      category: '餐饮',
      account: '微信',
    );
    expect(controller.totalAssetsCents, 995000);

    // 大额资产纯整数四舍五入
    controller.setTotalAssets(
      Money.maxCents,
      asOf: future.add(const Duration(minutes: 1)),
      updateMonthlyBaseline: true,
    );
    expect(controller.lockedAssetsCents, (Money.maxCents * 40 + 50) ~/ 100);
    expect(
      controller.monthlyNonEssentialCapCents,
      (controller.monthlyBaselineMovableAssetsCents * 5 + 50) ~/ 100,
    );

    // revision 随 refresh 自增
    final beforeRev = controller.revision;
    controller.refresh();
    expect(controller.revision, beforeRev + 1);

    controller.dispose();
  });

  test('自有 CSV 回导同秒同额两笔无单号记录不碰撞且复导可去重', () {
    final csv = [
      '日期,类型,分类,金额(元),账户,商家,备注,来源,交易单号',
      '2026-12-28 12:00:00,支出,餐饮,15.00,微信,瑞幸,拿铁,手动,',
      '2026-12-28 12:00:00,支出,餐饮,15.00,微信,瑞幸,拿铁,手动,',
      '2026-12-28 12:00:00,支出,餐饮,15.00,微信,瑞幸,拿铁,手动,',
      '2026-12-28 12:00:00,支出,餐饮,15.00,微信,瑞幸,拿铁,微信导入,WX123',
    ].join('\n');
    final bytes = Uint8List.fromList(utf8.encode(csv));

    final parsed = BillImporter.parseBytes(bytes, fileName: 'export.csv');
    expect(parsed.entries.length, 4);
    final ids = parsed.entries.map((e) => e.externalId).toList();
    expect(ids.toSet().length, 4);
    expect(ids[0]!.endsWith('#2'), isFalse);
    expect(ids[1]!.endsWith('#2'), isTrue);
    expect(ids[2]!.endsWith('#3'), isTrue);
    expect(ids[3], 'WX123');

    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 12, 28));
    addTearDown(controller.dispose);

    final plan1 = controller.buildImportPlan([parsed]);
    expect(plan1.entries.length, 4);
    final write1 = controller.importPlan(plan1);
    expect(write1.inserted, 4);
    expect(write1.duplicates, 0);

    // 再次回导同一文件全部识别为重复
    final plan2 = controller.buildImportPlan([parsed]);
    expect(plan2.entries, isEmpty);
    expect(plan2.duplicateCount, 4);
  });

  test('nextPlannedBill 缓存与周期账单 _recurringDirty 刷新失效正确', () {
    final store = LedgerStore.inMemory();
    final now = DateTime.now();
    final controller = LedgerController(store, now: now);
    addTearDown(controller.dispose);

    expect(controller.nextPlannedBill(), isNull);
    expect(controller.nextPlannedBill(), isNull);

    final ruleId = controller.addRecurringRule(
      RecurringRule(
        title: '宽带',
        amountCents: 9900,
        category: '通讯',
        account: '支付宝',
        frequency: RecurringFrequency.monthly,
        dayOfMonth: now.day,
        startDate: DateTime(now.year, now.month, 1),
        active: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final first = controller.nextPlannedBill();
    expect(first, isNotNull);
    expect(first!.rule.title, '宽带');
    // 缓存命中返回同一对象实例
    expect(identical(controller.nextPlannedBill(), first), isTrue);

    controller.toggleRecurringRuleActive(ruleId, false);
    expect(controller.nextPlannedBill(), isNull);
  });

  test('旧版仅含 assets.anchorDate 设置仍可兼容回退加载', () {
    final store = LedgerStore.inMemory();
    store.writeSetting('assets.baseCents', '500000');
    store.writeSetting('assets.anchorEntryId', '0');
    store.writeSetting('assets.anchorDate', '2026-12-20');
    store.writeSetting('assets.updatedDate', '2026-12-20');
    store.insert(
      _makeEntry(
        occurredAt: DateTime(2026, 12, 20, 8),
        direction: EntryDirection.income,
        amountCents: 10000,
      ),
    );
    final controller = LedgerController(store, now: DateTime(2026, 12, 20, 12));
    addTearDown(controller.dispose);
    // anchorDate 为 2026-12-20 00:00:00，所以同日 08:00 的记录应计入增量
    expect(controller.assetsDeltaCents, 10000);
    expect(controller.totalAssetsCents, 510000);
  });
}
