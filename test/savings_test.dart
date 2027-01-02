import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/ledger_assistant.dart';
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

  test('非刚需月上限与不可动资产按月初基准固定，当前可动资产随收支实时变化', () {
    final store = LedgerStore.inMemory();
    final anchor = DateTime(2026, 12, 10, 10);
    final controller = LedgerController(store, now: anchor);
    controller.setTotalAssets(1000000, asOf: anchor);
    expect(controller.monthlyBaselineMonth, '2026-12');
    expect(controller.monthlyBaselineDate, '2026-12-10');
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.movableAssetsCents, 600000);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    // 同月新增收入：总资产与实时可动资产上涨，月初基准/不可动资产/非刚需上限保持固定
    controller.addManual(
      occurredAt: DateTime(2026, 12, 11, 9),
      direction: EntryDirection.income,
      amountCents: 100000,
      category: '奖金',
      account: '银行卡',
    );
    expect(controller.totalAssetsCents, 1100000);
    expect(controller.movableAssetsCents, 700000);
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    // 同月新增支出：总资产与实时可动资产下降，月初基准/不可动资产/非刚需上限仍固定
    controller.addManual(
      occurredAt: DateTime(2026, 12, 12, 18),
      direction: EntryDirection.expense,
      amountCents: 250000,
      category: '旅行',
      account: '微信',
    );
    expect(controller.totalAssetsCents, 850000);
    expect(controller.movableAssetsCents, 450000);
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.monthlyNonEssentialCapCents, 30000);
  });

  test('跌破不可动底线时可动资产为负、标记触线并提示助手', () {
    final store = LedgerStore.inMemory();
    final anchor = DateTime(2026, 12, 5, 10);
    final controller = LedgerController(store, now: anchor);
    controller.setTotalAssets(1000000, asOf: anchor);

    controller.addManual(
      occurredAt: DateTime(2026, 12, 6, 12),
      direction: EntryDirection.expense,
      amountCents: 700000,
      category: '旅行',
      account: '银行卡',
    );

    expect(controller.totalAssetsCents, 300000);
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.movableAssetsCents, -100000);
    expect(controller.isLockedAssetsBreached, isTrue);
    expect(
      controller.lockedAssetsBreachCents,
      controller.lockedAssetsCents - controller.totalAssetsCents,
    );
    expect(controller.lockedAssetsBreachCents, 100000);
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    final reply = LedgerAssistant.answer(
      controller: controller,
      rawQuery: '本月非刚需额度还剩多少',
      now: DateTime(2026, 12, 7),
    );
    expect(reply.text, contains('已低于不可动底线'));
    expect(reply.text, contains('¥1,000'));
  });

  test('月中手动核对总资产默认不改月初基准，勾选后同步更新基准与上限', () {
    final store = LedgerStore.inMemory();
    final initial = DateTime(2026, 12, 1, 9);
    final midMonth = DateTime(2026, 12, 15, 14);
    final controller = LedgerController(store, now: initial);
    controller.setTotalAssets(1000000, asOf: initial);

    // 默认 updateMonthlyBaseline: false，仅校正当前总资产
    controller.setTotalAssets(1500000, asOf: midMonth);
    expect(controller.totalAssetsCents, 1500000);
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.monthlyBaselineDate, '2026-12-01');
    expect(controller.lockedAssetsCents, 400000);
    expect(controller.movableAssetsCents, 1100000);
    expect(controller.monthlyNonEssentialCapCents, 30000);

    // 显式 updateMonthlyBaseline: true，更新月初基准并重算不可动资产与非刚需上限
    controller.setTotalAssets(
      2000000,
      asOf: DateTime(2026, 12, 20, 10),
      updateMonthlyBaseline: true,
    );
    expect(controller.totalAssetsCents, 2000000);
    expect(controller.monthlyBaselineAssetsCents, 2000000);
    expect(controller.monthlyBaselineDate, '2026-12-20');
    expect(controller.lockedAssetsCents, 800000);
    expect(controller.movableAssetsCents, 1200000);
    expect(controller.monthlyNonEssentialCapCents, 60000);
  });

  test('跨月自动刷新基准（新控制器与 handleAppResumed，含固定月收入先入账再快照）', () {
    // 场景 1：新控制器跨月启动自动按上月末最新总资产刷新基准
    final store1 = LedgerStore.inMemory();
    final decNow = DateTime(2026, 12, 15, 10);
    final decController = LedgerController(store1, now: decNow);
    decController.setTotalAssets(1000000, asOf: decNow);
    decController.addManual(
      occurredAt: DateTime(2026, 12, 20, 10),
      direction: EntryDirection.income,
      amountCents: 300000,
      category: '奖金',
      account: '银行卡',
    );
    decController.addManual(
      occurredAt: DateTime(2026, 12, 25, 18),
      direction: EntryDirection.expense,
      amountCents: 100000,
      category: '餐饮',
      account: '微信',
    );
    expect(decController.totalAssetsCents, 1200000);
    expect(decController.monthlyBaselineAssetsCents, 1000000);

    final janController = LedgerController(store1, now: DateTime(2027, 1, 1, 8));
    expect(janController.monthlyBaselineMonth, '2027-01');
    expect(janController.monthlyBaselineDate, '2027-01-01');
    expect(janController.monthlyBaselineAssetsCents, 1200000);
    expect(janController.lockedAssetsCents, 480000);
    expect(janController.movableAssetsCents, 720000);
    expect(janController.monthlyNonEssentialCapCents, 36000);

    // 场景 2：前台恢复 handleAppResumed 跨月，固定月收入先入账后再截取新月基准
    final store2 = LedgerStore.inMemory();
    // 直接写入 2026-12 已发放状态，避免 saveSalarySettings 使用真实系统时钟
    store2.writeSetting('salary.enabled', '1');
    store2.writeSetting('salary.cents', '500000');
    store2.writeSetting('salary.startMonth', '2026-12');
    store2.writeSetting('salary.lastMonth', '2026-12');

    final resumedController = LedgerController(
      store2,
      now: DateTime(2026, 12, 31, 23, 50),
    );
    resumedController.setTotalAssets(
      1000000,
      asOf: DateTime(2026, 12, 31, 23, 50),
    );
    expect(resumedController.monthlyBaselineMonth, '2026-12');
    expect(resumedController.monthlyBaselineAssetsCents, 1000000);

    resumedController.handleAppResumed(now: DateTime(2027, 1, 1, 0, 5));
    expect(store2.entryByExternal('auto_salary', 'auto-salary:2027-01'), isNotNull);
    expect(resumedController.totalAssetsCents, 1500000);
    expect(resumedController.monthlyBaselineMonth, '2027-01');
    expect(resumedController.monthlyBaselineDate, '2027-01-01');
    expect(resumedController.monthlyBaselineAssetsCents, 1500000);
    expect(resumedController.lockedAssetsCents, 600000);
    expect(resumedController.movableAssetsCents, 900000);
    expect(resumedController.monthlyNonEssentialCapCents, 45000);
  });

  test('旧版数据升级兼容：无月初基准键时按当前总资产初始化基准', () {
    final store = LedgerStore.inMemory();
    final anchor = DateTime(2026, 12, 10, 9);
    store.writeSetting('assets.baseCents', '1000000');
    store.writeSetting('assets.anchorAt', anchor.toIso8601String());
    store.writeSetting('assets.anchorDate', '2026-12-10');
    store.writeSetting('assets.updatedDate', '2026-12-10');
    store.writeSetting('assets.anchorEntryId', '0');

    // 直接写入一笔锚点后收入，保持 baseline* 键完全不存在（null）
    final postAnchor = DateTime(2026, 12, 12, 12);
    store.insert(
      LedgerEntry(
        occurredAt: postAnchor,
        direction: EntryDirection.income,
        amountCents: 200000,
        category: '奖金',
        account: '银行卡',
        merchant: '',
        note: '',
        source: 'manual',
        createdAt: postAnchor,
        updatedAt: postAnchor,
      ),
    );
    expect(store.readSetting('assets.baselineMonth'), isNull);
    expect(store.readSetting('assets.baselineCents'), isNull);
    expect(store.readSetting('assets.baselineDate'), isNull);

    // 验证升级时以实时 totalAssetsCents（12,000）而非仅 baseCents（10,000）初始化
    final upgraded = LedgerController(store, now: DateTime(2026, 12, 20, 10));
    expect(upgraded.totalAssetsCents, 1200000);
    expect(upgraded.monthlyBaselineAssetsCents, 1200000);
    expect(upgraded.monthlyBaselineMonth, '2026-12');
    expect(upgraded.monthlyBaselineDate, '2026-12-20');
    expect(upgraded.lockedAssetsCents, 480000);
    expect(upgraded.monthlyNonEssentialCapCents, 36000);
    expect(store.readSetting('assets.baselineCents'), '1200000');
    expect(store.readSetting('assets.baselineMonth'), '2026-12');
    expect(store.readSetting('assets.baselineDate'), '2026-12-20');
  });

  test('清空总资产同时清理月初基准内存状态与持久化设置键', () {
    final store = LedgerStore.inMemory();
    final now = DateTime(2026, 12, 20, 10);
    final controller = LedgerController(store, now: now);
    controller.setTotalAssets(1000000, asOf: now);
    expect(controller.monthlyBaselineAssetsCents, 1000000);
    expect(controller.monthlyBaselineMonth, '2026-12');
    expect(controller.monthlyBaselineDate, '2026-12-20');

    controller.setTotalAssets(0, asOf: DateTime(2026, 12, 21, 10));
    expect(controller.hasTotalAssets, isFalse);
    expect(controller.totalAssetsCents, 0);
    expect(controller.monthlyBaselineAssetsCents, 0);
    expect(controller.monthlyBaselineMonth, '');
    expect(controller.monthlyBaselineDate, '');
    expect(controller.lockedAssetsCents, 0);
    expect(controller.movableAssetsCents, 0);
    expect(controller.monthlyNonEssentialCapCents, 0);
    expect(controller.isLockedAssetsBreached, isFalse);
    expect(store.readSetting('assets.baselineCents'), '0');
    expect(store.readSetting('assets.baselineMonth'), '');
    expect(store.readSetting('assets.baselineDate'), '');
  });

  testWidgets('核对总资产弹窗默认不更新月初基准，勾选后重算不可动资产与非刚需上限', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 10, 10);
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    controller.setTotalAssets(1000000, asOf: now);

    await tester.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => Scaffold(body: SavingsPage(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('¥10,000'), findsOneWidget);
    expect(find.text('¥4,000'), findsOneWidget);
    expect(find.text('¥300'), findsOneWidget);

    // 第一次核对：默认不勾选「同时更新本月月初基准」
    await tester.ensureVisible(find.byKey(const Key('edit-total-assets')));
    await tester.tap(find.byKey(const Key('edit-total-assets')));
    await tester.pumpAndSettle();

    final checkboxFinder = find.byKey(
      const Key('update-monthly-baseline-checkbox'),
    );
    expect(checkboxFinder, findsOneWidget);
    expect(tester.widget<CheckboxListTile>(checkboxFinder).value, isFalse);

    await tester.enterText(find.byType(TextField), '15000');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('¥15,000'), findsOneWidget);
    expect(find.text('¥4,000'), findsOneWidget);
    expect(find.text('¥11,000'), findsOneWidget);
    expect(find.text('¥300'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 第二次核对：勾选后保存，不可动资产与非刚需上限同步重算
    await tester.ensureVisible(find.byKey(const Key('edit-total-assets')));
    await tester.tap(find.byKey(const Key('edit-total-assets')));
    await tester.pumpAndSettle();

    await tester.tap(checkboxFinder);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(checkboxFinder).value, isTrue);

    await tester.enterText(find.byType(TextField), '20000');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('¥20,000'), findsOneWidget);
    expect(find.text('¥8,000'), findsOneWidget);
    expect(find.text('¥12,000'), findsOneWidget);
    expect(find.text('¥600'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('跌破不可动底线显示警示，隐藏金额彻底遮蔽且 1.5 倍字号不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final anchor = DateTime(2026, 12, 10, 10);
    final controller = LedgerController(LedgerStore.inMemory(), now: anchor);
    controller.setTotalAssets(1000000, asOf: anchor);
    controller.addManual(
      occurredAt: DateTime(2026, 12, 11, 12),
      direction: EntryDirection.expense,
      amountCents: 700000,
      category: '旅行',
      account: '银行卡',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => Scaffold(body: SavingsPage(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('已触及不可动底线'), findsOneWidget);
    expect(find.text('-¥1,000'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 隐藏金额模式下不得泄露任何 ¥、触线警示，月初基准显示遮蔽符
    controller.setAmountsHidden(true);
    await tester.pumpAndSettle();

    expect(find.textContaining('¥'), findsNothing);
    expect(find.textContaining('已触及不可动底线'), findsNothing);
    expect(find.text('2026-12 月初基准 ••••'), findsOneWidget);
    expect(find.text('••••'), findsWidgets);
    expect(tester.takeException(), isNull);

    // 1.5 倍字号下显示触线状态仍不溢出
    controller.setAmountsHidden(false);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.textContaining('已触及不可动底线'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
