import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/sheets/day_detail_sheet.dart';
import 'package:jianzhang/ui/widgets/seal_stamp.dart';
import 'package:jianzhang/ui/widgets/timeline_ruler.dart';

DateTime _baseDay() {
  final realToday = dateOnly(DateTime.now());
  return DateTime(realToday.year, realToday.month, 15);
}

LedgerController _seedController() {
  final store = LedgerStore.inMemory();
  final today = _baseDay();
  final yesterday = today.subtract(const Duration(days: 1));
  final lastMonth = DateTime(today.year, today.month - 1, 12, 12);

  void add(DateTime at, int cents, EntryDirection dir, String cat, String name) {
    store.insert(
      LedgerEntry(
        occurredAt: at,
        direction: dir,
        amountCents: cents,
        category: cat,
        account: '微信',
        merchant: name,
        note: '',
        source: 'manual',
        createdAt: at,
        updatedAt: at,
      ),
    );
  }

  add(today, 3000, EntryDirection.expense, '餐饮', '午餐牛肉饭');
  add(today, 500, EntryDirection.expense, '交通', '地铁');
  add(yesterday, 9600, EntryDirection.expense, '学习', '设计年鉴');
  add(lastMonth, 12000, EntryDirection.expense, '购物', '上月采购');
  add(DateTime(today.year, today.month, 1, 9), 200000, EntryDirection.income, '工资', '工资');

  return LedgerController(store, now: today)..setMonthGoal(80000);
}

Future<void> _pump(
  WidgetTester tester,
  LedgerController controller, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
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
  testWidgets('B2 首页展示闲章、时间轴、月概览与整月流水入口，不常驻逐日明细', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller);

    expect(find.byType(ChineseSealStamp), findsOneWidget);
    expect(find.byType(TimelineRuler), findsOneWidget);
    expect(find.byKey(const Key('b2-month-ledger-row')), findsOneWidget);
    expect(find.text('本月支出'), findsOneWidget);
    // 首页不再常驻独立账目卡片（只在焦点摘要预览名称）
    expect(find.text('设计年鉴'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('同月切日不改月支出，跨月切日月概览跟随切换', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller);
    final today = _baseDay();
    final yesterday = today.subtract(const Duration(days: 1));
    final thisMonthExpense = controller.summary.expenseCents;

    controller.selectDay(yesterday);
    await tester.pumpAndSettle();
    expect(controller.summary.expenseCents, thisMonthExpense);
    expect(find.text('¥96'), findsOneWidget);

    final lastMonthDay = DateTime(today.year, today.month - 1, 12);
    controller.selectDay(lastMonthDay);
    await tester.pumpAndSettle();
    expect(controller.summary.expenseCents, 12000);
    expect(find.text('当月支出'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('底部明细面板支持切日且关闭后停在原日期', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller);
    final today = _baseDay();
    final yesterday = today.subtract(const Duration(days: 1));

    await tester.tap(find.byKey(const Key('b2-summary-hit')));
    await tester.pumpAndSettle();
    expect(find.text('午餐牛肉饭'), findsOneWidget);

    await tester.tap(find.byKey(const Key('day-sheet-prev')));
    await tester.pumpAndSettle();
    expect(isSameDay(controller.selectedDay, yesterday), isTrue);
    expect(find.text('设计年鉴'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(isSameDay(controller.selectedDay, yesterday), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('整月流水支持在时间轴上看并跳回对应日期', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller);
    final today = _baseDay();
    final yesterday = today.subtract(const Duration(days: 1));

    await tester.tap(find.byKey(const Key('b2-month-ledger-row')));
    await tester.pumpAndSettle();
    expect(find.text('设计年鉴'), findsOneWidget);

    // 点击昨天的「在时间轴上看」（第 0 组是今天，第 1 组是昨天，最后一组是月初工资）
    final jumpButtons = find.text('在时间轴上看');
    expect(jumpButtons, findsNWidgets(3));
    await tester.tap(jumpButtons.at(1));
    await tester.pumpAndSettle();
    expect(isSameDay(controller.selectedDay, yesterday), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('隐藏金额遮蔽首页、明细面板和整月流水金额', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller);

    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(controller.amountsHidden, isTrue);
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('¥'), findsNothing);

    await tester.tap(find.byKey(const Key('b2-summary-hit')));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('¥'), findsNothing);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('b2-month-ledger-row')));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('¥'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('formatB2DateTitle 不重复星期', (tester) async {
    final now = DateTime(2026, 12, 21);
    expect(formatB2DateTitle(DateTime(2026, 12, 21), now: now), '12月21日 周一 · 今天');
    expect(formatB2DateTitle(DateTime(2026, 12, 20), now: now), '12月20日 周日 · 昨天');
    expect(formatB2DateTitle(DateTime(2026, 12, 18), now: now), '12月18日 周五');
  });

  testWidgets('390px 1.5倍字号无溢出', (tester) async {
    final controller = _seedController();
    await _pump(tester, controller, textScale: 1.5);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('b2-month-toggle')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('首页显示本月非刚需剩余并响应隐藏金额，统计页同步遮蔽', (tester) async {
    final controller = _seedController();
    final today = _baseDay();
    controller.setTotalAssets(1000000, asOf: today); // 上限 ¥300
    controller.addManual(
      occurredAt: today,
      direction: EntryDirection.expense,
      amountCents: 10000,
      category: '娱乐',
      account: '微信',
      merchant: '演出票',
    );
    await _pump(tester, controller);

    expect(find.byKey(const Key('b2-non-essential-row')), findsOneWidget);
    expect(find.text('本月非刚需剩余'), findsOneWidget);
    expect(find.textContaining('上限'), findsOneWidget);

    // 隐藏金额后，首页非刚需和统计页所有 ¥ 金额均被遮蔽
    controller.setAmountsHidden(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('¥'), findsNothing);

    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('¥'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
