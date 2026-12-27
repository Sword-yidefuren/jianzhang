import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/pages/savings_page.dart';

void main() {
  test('固定月收入自动生成，重复开启不重复入账', () {
    final store = LedgerStore.inMemory();
    final now = DateTime.now();
    final currentKey =
        'auto-salary:${now.year}-${now.month.toString().padLeft(2, '0')}';
    final next = DateTime(now.year, now.month + 1, 5, 12);
    final nextKey =
        'auto-salary:${next.year}-${next.month.toString().padLeft(2, '0')}';
    final controller = LedgerController(store, now: now);

    expect(controller.salaryEnabled, isFalse);
    controller.saveSalarySettings(enabled: true, cents: 1200000);
    expect(controller.salaryEnabled, isTrue);
    expect(controller.salaryCents, 1200000);
    expect(controller.summary.incomeCents, 1200000);

    final current = store.entryByExternal('auto_salary', currentKey);
    expect(current, isNotNull);
    expect(current!.amountCents, 1200000);
    expect(current.direction, EntryDirection.income);
    expect(current.category, '工资');

    controller.saveSalarySettings(enabled: true, cents: 1200000);
    expect(
      store.allEntries().where((entry) => entry.source == 'auto_salary').length,
      1,
    );

    final december = LedgerController(store, now: next);
    expect(december.summary.incomeCents, 1200000);
    expect(store.entryByExternal('auto_salary', nextKey), isNotNull);
    expect(
      store.allEntries().where((entry) => entry.source == 'auto_salary').length,
      2,
    );

    december.saveSalarySettings(enabled: false, cents: 1200000);
    expect(december.salaryEnabled, isFalse);
    expect(
      store.allEntries().where((entry) => entry.source == 'auto_salary').length,
      2,
    );
  });

  test('存钱目标与口号写入设置并在新控制器中恢复', () {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime.now());
    controller.setMonthGoal(500000);
    controller.setYearGoal(6000000);
    controller.setSavingsSlogan('存够钱买手机');

    expect(controller.monthGoalCents, 500000);
    expect(controller.yearGoalCents, 6000000);
    expect(controller.savingsSlogan, '存够钱买手机');

    final restored = LedgerController(store, now: DateTime.now());
    expect(restored.monthGoalCents, 500000);
    expect(restored.yearGoalCents, 6000000);
    expect(restored.savingsSlogan, '存够钱买手机');
  });

  test('总资产与 40% 不可动 / 60%×5% 非刚需上限持久化', () {
    final store = LedgerStore.inMemory();
    final now = DateTime(2026, 12, 24);
    final controller = LedgerController(store, now: now);
    controller.setTotalAssets(1000000, asOf: now);

    expect(controller.totalAssetsCents, 1000000);
    expect(controller.assetsUpdatedDate, '2026-12-24');
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.movableAssetsCents, 600000);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    final restored = LedgerController(store, now: now);
    expect(restored.totalAssetsCents, 1000000);
    expect(restored.assetsUpdatedDate, '2026-12-24');
    expect(restored.monthlyNonEssentialCapCents, 30000);
  });

  testWidgets('存钱页录入总资产、隐私隐藏遮蔽且 1.5 倍字号不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = LedgerController(LedgerStore.inMemory());
    await tester.pumpWidget(
      JianzhangApp(controller: controller),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();
    expect(find.text('总资产与非刚需额度'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('edit-total-assets')));
    await tester.tap(find.byKey(const Key('edit-total-assets')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '10000');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('¥10,000'), findsOneWidget);
    expect(find.text('¥4,000'), findsOneWidget);
    expect(find.text('¥6,000'), findsOneWidget);
    expect(find.text('¥300'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.setAmountsHidden(true);
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('¥'), findsNothing);
    expect(tester.takeException(), isNull);

    // 1.5x 字号下不溢出
    controller.setAmountsHidden(false);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SavingsPage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('总资产随核对基准之后的新增收支动态变动，历史补记不重复计入', () {
    final store = LedgerStore.inMemory();
    final anchor = DateTime(2026, 12, 20);
    final controller = LedgerController(store, now: anchor);
    // 核对前已有的历史收入（已在基准 10,000 中）
    controller.addManual(
      occurredAt: DateTime(2026, 12, 10, 12),
      direction: EntryDirection.income,
      amountCents: 500000,
      category: '工资',
      account: '银行卡',
    );
    controller.setTotalAssets(1000000, asOf: anchor);
    expect(controller.totalAssetsCents, 1000000);
    expect(controller.assetsDeltaCents, 0);

    // 核对后新增收入 +2,000
    final incId = controller.addManual(
      occurredAt: DateTime(2026, 12, 21, 10),
      direction: EntryDirection.income,
      amountCents: 200000,
      category: '奖金',
      account: '银行卡',
    );
    expect(controller.assetsDeltaCents, 200000);
    expect(controller.totalAssetsCents, 1200000);

    // 核对后新增支出 -500
    controller.addManual(
      occurredAt: DateTime(2026, 12, 22, 18),
      direction: EntryDirection.expense,
      amountCents: 50000,
      category: '旅行',
      account: '微信',
    );
    expect(controller.assetsDeltaCents, 150000);
    expect(controller.totalAssetsCents, 1150000);

    // 补记核对日期之前的历史账单，不改变当前总资产
    controller.addManual(
      occurredAt: DateTime(2026, 12, 15, 12),
      direction: EntryDirection.expense,
      amountCents: 80000,
      category: '购物',
      account: '微信',
    );
    expect(controller.assetsDeltaCents, 150000);
    expect(controller.totalAssetsCents, 1150000);

    // 编辑或删除核对后的记录会同步更新总资产
    final inc = store.allEntries().firstWhere((e) => e.id == incId);
    controller.updateEntry(inc.copyWith(amountCents: 100000));
    expect(controller.totalAssetsCents, 1050000);
    controller.deleteEntry(incId);
    expect(controller.totalAssetsCents, 950000);

    // 重新核对后增量归零
    controller.setTotalAssets(1000000, asOf: DateTime(2026, 12, 25));
    expect(controller.assetsDeltaCents, 0);
    expect(controller.totalAssetsCents, 1000000);
  });

  test('非刚需分类持久化并影响当月已用与剩余额度', () {
    final store = LedgerStore.inMemory();
    final today = DateTime.now();
    final controller = LedgerController(store, now: today);
    controller.setTotalAssets(1000000, asOf: today); // 非刚需上限 ¥300
    controller.addManual(
      occurredAt: today,
      direction: EntryDirection.expense,
      amountCents: 10000,
      category: '旅行',
      account: '微信',
    );
    controller.addManual(
      occurredAt: today,
      direction: EntryDirection.expense,
      amountCents: 5000,
      category: '餐饮',
      account: '微信',
    );
    // 默认含旅行、不含餐饮（此时总资产随两笔支出降为 9,850）
    expect(controller.currentMonthNonEssentialSpentCents, 10000);
    expect(
      controller.currentMonthNonEssentialRemainingCents,
      controller.monthlyNonEssentialCapCents - 10000,
    );

    // 自定义仅保留人情、娱乐、旅行
    controller.setNonEssentialCategories({'人情', '娱乐', '旅行'});
    final restored = LedgerController(store, now: today);
    expect(restored.nonEssentialCategories, {'人情', '娱乐', '旅行'});
  });

  test('非刚需月上限随今日新增收入实时变化', () {
    final store = LedgerStore.inMemory();
    final today = DateTime.now();
    final controller = LedgerController(store, now: today);
    controller.setTotalAssets(1000000, asOf: today);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    controller.addManual(
      occurredAt: today,
      direction: EntryDirection.income,
      amountCents: 100000,
      category: '奖金',
      account: '银行卡',
    );
    expect(controller.totalAssetsCents, 1100000);
    expect(controller.monthlyNonEssentialCapCents, 33000);
  });
}
