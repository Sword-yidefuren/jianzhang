import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/ledger_assistant.dart';
import 'package:jianzhang/domain/recurring_schedule.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/pages/recurring_bills_page.dart';

RecurringRule _rule({
  int? id,
  required String title,
  required int cents,
  String category = '娱乐',
  RecurringFrequency freq = RecurringFrequency.monthly,
  required DateTime startDate,
  int? dayOfMonth,
  int? monthOfYear,
  bool active = true,
}) {
  return RecurringRule(
    id: id,
    title: title,
    amountCents: cents,
    category: category,
    account: '微信',
    frequency: freq,
    dayOfMonth: dayOfMonth ?? startDate.day,
    monthOfYear:
        monthOfYear ??
        (freq == RecurringFrequency.yearly ? startDate.month : null),
    startDate: dateOnly(startDate),
    active: active,
    createdAt: startDate,
    updatedAt: startDate,
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  LedgerController controller, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(JianzhangApp(controller: controller));
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await tester.pumpAndSettle();
}

void main() {
  group('RecurringSchedule 推算引擎', () {
    test('每月 31 号在小月与 2 月钳位，每年 2 月 29 号在平年钳位', () {
      final monthly = _rule(
        id: 1,
        title: '房租',
        cents: 300000,
        category: '居住',
        startDate: DateTime(2026, 1, 31),
      );
      final leapYearly = _rule(
        id: 2,
        title: '年费',
        cents: 9800,
        freq: RecurringFrequency.yearly,
        startDate: DateTime(2024, 2, 29),
      );
      final once = _rule(
        id: 3,
        title: '车票',
        cents: 24000,
        category: '交通',
        freq: RecurringFrequency.once,
        startDate: DateTime(2026, 4, 10),
      );
      final paused = _rule(
        id: 4,
        title: '已暂停',
        cents: 1500,
        startDate: DateTime(2026, 1, 5),
        active: false,
      );

      final janToApr = RecurringSchedule.instancesInRange(
        rules: [monthly, leapYearly, once, paused],
        records: const [],
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 4, 30),
        today: DateTime(2026, 2, 1),
      );

      final rentDates = janToApr
          .where((p) => p.rule.id == 1)
          .map((p) => compactDate(p.dueDate))
          .toList();
      expect(rentDates, [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
        '2026-04-30',
      ]);

      final yearlyDates = janToApr
          .where((p) => p.rule.id == 2)
          .map((p) => compactDate(p.dueDate))
          .toList();
      expect(yearlyDates, ['2026-02-28']);

      final onceDates = janToApr
          .where((p) => p.rule.id == 3)
          .map((p) => compactDate(p.dueDate))
          .toList();
      expect(onceDates, ['2026-04-10']);

      expect(janToApr.where((p) => p.rule.id == 4), isEmpty);
    });
  });

  group('周期账单核心不变量', () {
    test('待扣不计入支出/结余/资产；实付/删除/关联/跳过/改价均符合预期', () {
      final today = DateTime(2026, 12, 20);
      final controller = LedgerController(LedgerStore.inMemory(), now: today);
      addTearDown(controller.dispose);
      controller.setTotalAssets(1000000, asOf: today);

      final ruleId = controller.addRecurringRule(
        _rule(
          title: '音乐会员',
          cents: 2200,
          category: '娱乐',
          startDate: DateTime(2026, 12, 22),
        ),
      );

      // 添加待扣后，实际支出、结余、总资产一律不变
      expect(controller.summary.expenseCents, 0);
      expect(controller.summary.netCents, 0);
      expect(controller.totalAssetsCents, 1000000);
      expect(controller.pendingPlannedCentsForMonth(today, today: today), 2200);

      // 记为实付：写入 1 笔真实账目，该期变为 paid，不重复计入待扣
      var decPlan = controller
          .plannedBillsForMonth(today, today: today)
          .single;
      final entryId = controller.markPlannedBillPaid(decPlan);
      expect(controller.summary.expenseCents, 2200);
      expect(controller.totalCount, 1);
      expect(controller.pendingPlannedCentsForMonth(today, today: today), 0);
      decPlan = controller.plannedBillsForMonth(today, today: today).single;
      expect(decPlan.isPaid, isTrue);

      // 改价只影响未来未核对期次，不改历史实付账目
      final savedRule = controller.recurringRules.first;
      controller.updateRecurringRule(savedRule.copyWith(amountCents: 2500));
      expect(controller.store.byId(entryId)!.amountCents, 2200);
      final janPlan = controller
          .plannedBillsForMonth(DateTime(2027, 1), today: today)
          .single;
      expect(janPlan.rule.amountCents, 2500);

      // 删除该实付账目后，该期自动回到未核对
      controller.deleteEntry(entryId);
      expect(controller.pendingPlannedCentsForMonth(today, today: today), 2500);
      expect(
        controller.plannedBillsForMonth(today, today: today).single.isUnresolved,
        isTrue,
      );

      // 关联已有账目不新增重复账目
      final existingId = controller.addManual(
        occurredAt: DateTime(2026, 12, 22, 11),
        direction: EntryDirection.expense,
        amountCents: 2500,
        category: '娱乐',
        account: '微信',
        merchant: '网易云音乐',
      );
      final unresolved = controller
          .plannedBillsForMonth(today, today: today)
          .single;
      final candidates = controller.candidateMatchesForPlanned(unresolved);
      expect(candidates.any((e) => e.id == existingId), isTrue);
      controller.linkPlannedBillToEntry(unresolved, existingId);
      expect(controller.totalCount, 1);
      expect(controller.pendingPlannedCentsForMonth(today, today: today), 0);

      // 跳过下月本期不影响再下个月
      final janUnresolved = controller
          .plannedBillsForMonth(DateTime(2027, 1), today: today)
          .single;
      controller.skipPlannedBill(janUnresolved);
      expect(
        controller
            .plannedBillsForMonth(DateTime(2027, 1), today: today)
            .single
            .isSkipped,
        isTrue,
      );
      expect(
        controller
            .plannedBillsForMonth(DateTime(2027, 2), today: today)
            .single
            .isUnresolved,
        isTrue,
      );
      expect(ruleId, greaterThan(0));
    });
  });

  group('小助手联动', () {
    test('查待扣、非刚需含待扣试算、存钱预测扣待扣与隐藏阻断', () {
      final today = DateTime(2026, 12, 20);
      final controller = LedgerController(LedgerStore.inMemory(), now: today);
      addTearDown(controller.dispose);
      controller.setTotalAssets(1000000, asOf: today); // 非刚需上限 ¥300
      controller.addManual(
        occurredAt: DateTime(2026, 12, 10, 12),
        direction: EntryDirection.income,
        amountCents: 200000,
        category: '工资',
        account: '银行卡',
      );
      controller.addManual(
        occurredAt: DateTime(2026, 12, 15, 12),
        direction: EntryDirection.expense,
        amountCents: 22000,
        category: '娱乐',
        account: '微信',
        merchant: '演出',
      );
      controller.addRecurringRule(
        _rule(
          title: '视频年费',
          cents: 12000,
          category: '娱乐',
          freq: RecurringFrequency.yearly,
          startDate: DateTime(2026, 12, 26),
        ),
      );

      final planned = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '接下来要扣什么',
        now: today,
      );
      expect(planned.plannedItems.length, 1);
      expect(planned.text, contains('视频年费'));
      expect(planned.text, contains('¥120'));

      final ne = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '买副299元的耳机超了吗',
        now: today,
      );
      expect(ne.text, contains('待扣 ¥120'));

      final save = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '我这个月最后能存多少钱',
        now: today,
      );
      expect(save.text, contains('扣掉本月剩余待扣 ¥120'));

      controller.setAmountsHidden(true);
      final blocked = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '接下来要扣什么',
        now: today,
      );
      expect(blocked.lockedBlocked, isTrue);
      expect(blocked.plannedItems, isEmpty);
      expect(blocked.text, isNot(contains('视频年费')));
    });
  });

  group('周期账单 UI 联动', () {
    testWidgets('首页待扣提示、未来日焦点、明细处理、整月流水筛选与隐私遮蔽', (tester) async {
      final today = dateOnly(DateTime.now());
      // 若接近月底，取当月内较近的未来日，否则取 today + 1
      final lastDay = DateTime(today.year, today.month + 1, 0);
      final planDay = today.day < lastDay.day
          ? today.add(const Duration(days: 1))
          : today;
      final controller = LedgerController(LedgerStore.inMemory(), now: today);
      addTearDown(controller.dispose);
      controller.addRecurringRule(
        _rule(
          title: '视频年费',
          cents: 9800,
          category: '娱乐',
          freq: RecurringFrequency.once,
          startDate: planDay,
        ),
      );

      await _pumpApp(tester, controller);
      expect(find.byKey(const Key('b2-next-planned-row')), findsOneWidget);
      expect(find.byKey(const Key('b2-month-pending-line')), findsOneWidget);
      expect(find.textContaining('视频年费'), findsWidgets);

      // 选中计划日并验证焦点与明细处理
      controller.selectDay(planDay);
      await tester.pumpAndSettle();
      if (planDay.isAfter(today)) {
        expect(find.text('待扣 ¥98'), findsOneWidget);
      }

      // 隐藏金额时首页无 ¥ 泄露
      controller.setAmountsHidden(true);
      await tester.pumpAndSettle();
      expect(find.textContaining('¥'), findsNothing);

      // 打开明细面板，也无 ¥ 泄露
      await tester.tap(find.byKey(const Key('b2-summary-hit')));
      await tester.pumpAndSettle();
      expect(find.text('待扣计划'), findsWidgets);
      expect(find.text('记为实付'), findsOneWidget);
      expect(find.textContaining('¥'), findsNothing);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();

      // 整月流水「待扣」筛选无 ¥ 泄露，且可跳回时间轴
      await tester.tap(find.byKey(const Key('b2-month-ledger-row')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month-filter-planned')));
      await tester.pumpAndSettle();
      expect(find.text('视频年费'), findsOneWidget);
      expect(find.textContaining('¥'), findsNothing);
      await tester.tap(find.text('在时间轴上看 ›'));
      await tester.pumpAndSettle();
      expect(isSameDay(controller.selectedDay, planDay), isTrue);

      // 恢复显示并在明细面板跳过本期
      controller.setAmountsHidden(false);
      await tester.tap(find.byKey(const Key('b2-summary-hit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跳过本期'));
      await tester.pumpAndSettle();
      expect(controller.pendingPlannedCentsForMonth(today, today: today), 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('周期管理页新建与暂停规则，1.5x 字号无溢出', (tester) async {
      final today = dateOnly(DateTime.now());
      final controller = LedgerController(LedgerStore.inMemory(), now: today);
      addTearDown(controller.dispose);
      await _pumpApp(tester, controller);

      await tester.tap(find.byKey(const Key('b2-next-planned-row')));
      await tester.pumpAndSettle();
      expect(find.byType(RecurringBillsPage), findsOneWidget);
      expect(find.text('还没有周期或未来待扣计划'), findsOneWidget);

      await tester.tap(find.byKey(const Key('recurring-add-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('recurring-title-input')),
        '音乐会员',
      );
      await tester.enterText(
        find.byKey(const Key('recurring-amount-input')),
        '22',
      );
      await tester.tap(find.byKey(const Key('recurring-save-btn')));
      await tester.pumpAndSettle();

      expect(controller.recurringRules.length, 1);
      expect(find.text('音乐会员'), findsWidgets);

      // 暂停规则
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(controller.recurringRules.first.active, isFalse);

      // 1.5x 字号下无溢出
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
