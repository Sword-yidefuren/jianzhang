import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/bill_importer.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/theme.dart';

BillParseResult _billResult(List<LedgerEntry> entries) {
  return BillParseResult(
    fileName: 'wechat.csv',
    source: BillSource.wechat,
    entries: entries,
    totalRows: entries.length,
    skippedRows: 0,
  );
}

LedgerEntry _imported({
  required DateTime at,
  required int cents,
  required EntryDirection direction,
  required String id,
  String account = '微信',
  String merchant = '老乡鸡',
}) {
  return LedgerEntry(
    occurredAt: at,
    direction: direction,
    amountCents: cents,
    category: direction == EntryDirection.income ? '红包' : '餐饮',
    account: account,
    merchant: merchant,
    source: 'wechat',
    externalId: id,
    createdAt: at,
    updatedAt: at,
  );
}

void main() {
  group('手记与导入防重复提示', () {
    test('同金额同账户且前后 1 天内标记疑似重复，默认跳过，勾选后可导入', () {
      final controller = LedgerController(
        LedgerStore.inMemory(),
        now: DateTime(2026, 12, 21),
      );
      addTearDown(controller.dispose);
      controller.addManual(
        occurredAt: DateTime(2026, 12, 20, 12),
        direction: EntryDirection.expense,
        amountCents: 2500,
        category: '餐饮',
        account: '微信',
        merchant: '午饭',
      );

      final plan = controller.buildImportPlan([
        _billResult([
          _imported(
            at: DateTime(2026, 12, 21, 13),
            cents: 2500,
            direction: EntryDirection.expense,
            id: 'wx-1',
          ),
        ]),
      ]);
      expect(plan.entries, isEmpty);
      expect(plan.possibleDuplicates.length, 1);

      // 默认不写入疑似重复
      final resDefault = controller.importPlan(plan);
      expect(resDefault.inserted, 0);
      expect(controller.totalCount, 1);

      // 显式勾选后写入
      final resInclude = controller.importPlan(
        plan,
        includePossibleIndices: const {0},
      );
      expect(resInclude.inserted, 1);
      expect(controller.totalCount, 2);
    });

    test('手记账户为「其他」时也可识别疑似重复', () {
      final controller = LedgerController(
        LedgerStore.inMemory(),
        now: DateTime(2026, 12, 21),
      );
      addTearDown(controller.dispose);
      controller.addManual(
        occurredAt: DateTime(2026, 12, 20, 12),
        direction: EntryDirection.expense,
        amountCents: 1800,
        category: '餐饮',
        account: '其他',
        merchant: '咖啡',
      );

      final plan = controller.buildImportPlan([
        _billResult([
          _imported(
            at: DateTime(2026, 12, 20, 12, 5),
            cents: 1800,
            direction: EntryDirection.expense,
            id: 'wx-2',
            account: '微信',
          ),
        ]),
      ]);
      expect(plan.entries, isEmpty);
      expect(plan.possibleDuplicates.length, 1);
    });

    test('1 对 1 匹配：两笔同额账单只匹配 1 笔手记，不误杀第二笔', () {
      final controller = LedgerController(
        LedgerStore.inMemory(),
        now: DateTime(2026, 12, 21),
      );
      addTearDown(controller.dispose);
      controller.addManual(
        occurredAt: DateTime(2026, 12, 20, 12),
        direction: EntryDirection.expense,
        amountCents: 2500,
        category: '餐饮',
        account: '微信',
        merchant: '午饭',
      );

      final plan = controller.buildImportPlan([
        _billResult([
          _imported(
            at: DateTime(2026, 12, 20, 12, 1),
            cents: 2500,
            direction: EntryDirection.expense,
            id: 'wx-3a',
          ),
          _imported(
            at: DateTime(2026, 12, 20, 19, 1),
            cents: 2500,
            direction: EntryDirection.expense,
            id: 'wx-3b',
          ),
        ]),
      ]);
      expect(plan.possibleDuplicates.length, 1);
      expect(plan.entries.length, 1);
    });

    test('超过 1 天或收支方向不同不误报', () {
      final controller = LedgerController(
        LedgerStore.inMemory(),
        now: DateTime(2026, 12, 21),
      );
      addTearDown(controller.dispose);
      controller.addManual(
        occurredAt: DateTime(2026, 12, 20, 12),
        direction: EntryDirection.expense,
        amountCents: 2500,
        category: '餐饮',
        account: '微信',
        merchant: '午饭',
      );

      final plan = controller.buildImportPlan([
        _billResult([
          _imported(
            at: DateTime(2026, 12, 22, 12),
            cents: 2500,
            direction: EntryDirection.expense,
            id: 'wx-diff-day',
          ),
          _imported(
            at: DateTime(2026, 12, 20, 12),
            cents: 2500,
            direction: EntryDirection.income,
            id: 'wx-diff-dir',
          ),
        ]),
      ]);
      expect(plan.possibleDuplicates, isEmpty);
      expect(plan.entries.length, 2);
    });
  });

  group('1.9 主题配色与字体分离', () {
    test('浅色与深色模式下主题色与收入色分离且不再硬编码 Segoe UI', () {
      AppColors.apply(Brightness.light);
      expect(AppColors.accent, isNot(AppColors.income));
      final lightTheme = AppTheme.current(Brightness.light);
      expect(lightTheme.textTheme.bodyMedium?.fontFamily, isNot('Segoe UI'));

      AppColors.apply(Brightness.dark);
      expect(AppColors.accent, isNot(AppColors.income));
      final darkTheme = AppTheme.current(Brightness.dark);
      expect(darkTheme.textTheme.bodyMedium?.fontFamily, isNot('Segoe UI'));

      // 恢复默认浅色以免影响后续测试状态
      AppColors.apply(Brightness.light);
    });
  });
}
