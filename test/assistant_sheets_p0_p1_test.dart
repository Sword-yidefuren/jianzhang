import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/ledger_assistant.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/privacy_lock_service.dart';
import 'package:jianzhang/ui/pages/import_page.dart';
import 'package:jianzhang/ui/pages/settings_page.dart';
import 'package:jianzhang/ui/sheets/entry_sheet.dart';
import 'package:jianzhang/ui/sheets/recurring_bill_sheet.dart';
import 'package:jianzhang/ui/theme.dart';

class _FakeAuthDriver implements PrivacyAuthDriver {
  _FakeAuthDriver(this.outcome);

  PrivacyAuthOutcome outcome;
  final List<String> reasons = [];

  @override
  Future<PrivacyAuthOutcome> authenticate({required String localizedReason}) async {
    reasons.add(localizedReason);
    return outcome;
  }
}

Widget _wrap(Widget child) {
  AppColors.apply(Brightness.light);
  return MaterialApp(
    theme: AppTheme.current(Brightness.light),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
}

LedgerController _seedController({DateTime? now}) {
  final store = LedgerStore.inMemory();
  final base = now ?? DateTime(2026, 12, 21, 12);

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

  // 2026-12（周一为 12-21）
  add(DateTime(2026, 12, 23, 12), 4500, EntryDirection.expense, '餐饮', '周三晚饭');
  add(DateTime(2026, 12, 20, 12), 300000, EntryDirection.expense, '购物', '大件家电');
  add(DateTime(2026, 12, 18, 12), 40000, EntryDirection.expense, '学习', '培训费');
  add(DateTime(2026, 12, 15, 12), 12000, EntryDirection.expense, '餐饮', '聚餐');
  add(DateTime(2026, 12, 10, 12), 8000, EntryDirection.expense, '交通', '打车');

  // 2026-11
  add(DateTime(2026, 11, 15, 12), 9900, EntryDirection.expense, '餐饮', '十一月午饭');

  // 2027-01
  add(DateTime(2027, 1, 5, 12), 6600, EntryDirection.expense, '娱乐', '一月电影');

  // 2026-10
  add(DateTime(2026, 10, 15, 12), 7700, EntryDirection.expense, '购物', '十月网购');

  return LedgerController(store, now: base);
}

void main() {
  final now = DateTime(2026, 12, 21, 12);

  tearDown(() {
    PrivacyLockService.resetForTest();
  });

  group('LedgerAssistant P0/P1 修复', () {
    test('#3 超大数字不抛 UnsupportedError，改用 Money.tryParseToCents', () {
      final controller = _seedController(now: now);
      controller.setTotalAssets(1000000, asOf: now);
      final huge = '9' * 310;

      final gtHuge = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过$huge的',
        now: now,
      );
      expect(gtHuge.text, contains('超出支持范围'));

      final neHuge = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '买$huge元超非刚需吗',
        now: now,
      );
      expect(neHuge.text, contains('超出支持范围'));

      final gtOverflow18 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过999999999999999999的',
        now: now,
      );
      expect(gtOverflow18.text, contains('超出支持范围'));
    });

    test('#14 非法月日返回错误提示，不静默滚转', () {
      final controller = _seedController(now: now);

      for (final q in ['2月30日花了多少', '13月1日花了多少', '99号花了多少', '13月花了多少']) {
        final reply = LedgerAssistant.answer(
          controller: controller,
          rawQuery: q,
          now: now,
        );
        expect(reply.text, contains('不存在'), reason: '查询: $q');
      }
    });

    test('#15 中文口语尾随进位、阈值不误入总结、相对时间统一基准、记账草稿排除范围词', () {
      final controller = _seedController(now: now);

      // 两千五 -> 2500 (仅命中 3000 元大件家电)
      final q2500 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过两千五的',
        now: now,
      );
      expect(q2500.text, contains('¥2,500'));
      expect(q2500.items.length, 1);
      expect(q2500.items.first.merchant, '大件家电');

      // 三百五 -> 350 (命中 3000 元 + 400 元 = 2 笔)
      final q350 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过三百五的',
        now: now,
      );
      expect(q350.text, contains('¥350'));
      expect(q350.items.length, 2);

      // 一百零五 -> 105 (不退化，命中 3000 + 400 + 120 = 3 笔)
      final q105 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过一百零五的',
        now: now,
      );
      expect(q105.text, contains('¥105'));
      expect(q105.items.length, 3);

      // 本月消费超过100 -> 阈值筛选而非整月总结
      final qSummaryGt = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月消费超过100',
        now: now,
      );
      expect(qSummaryGt.text, contains('超过 ¥100'));
      expect(qSummaryGt.items.length, 3);

      // selectedDay 在 10 月，相对时间仍基于 today (2026-12-21)
      controller.selectDay(DateTime(2026, 10, 15));

      final lastMonth = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '上个月花了多少',
        now: now,
      );
      expect(lastMonth.resolvedRange?.from, DateTime(2026, 11, 1));
      expect(lastMonth.items.any((e) => e.merchant == '十一月午饭'), isTrue);

      final nextMonth = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '下个月花了多少',
        now: now,
      );
      expect(nextMonth.resolvedRange?.from, DateTime(2027, 1, 1));
      expect(nextMonth.items.any((e) => e.merchant == '一月电影'), isTrue);

      final wed = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '周三花了多少',
        now: now,
      );
      expect(wed.resolvedRange?.from, DateTime(2026, 12, 23));
      expect(wed.items.any((e) => e.merchant == '周三晚饭'), isTrue);

      // 「这天」仍锚定 selectedDay (10月15日)
      final thisDay = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '这天花了多少',
        now: now,
      );
      expect(thisDay.resolvedRange?.from, DateTime(2026, 10, 15));
      expect(thisDay.items.any((e) => e.merchant == '十月网购'), isTrue);

      // 含月/周范围词不误判为记账草稿
      final notDraft1 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月 餐饮 500',
        now: now,
      );
      expect(notDraft1.recordDraft, isNull);

      final notDraft2 = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '上周 午饭 25',
        now: now,
      );
      expect(notDraft2.recordDraft, isNull);

      // 正常记账句仍识别草稿
      final validDraft = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '午饭 二十五块五',
        now: now,
      );
      expect(validDraft.recordDraft, isNotNull);
      expect(validDraft.recordDraft!.amountCents, 2550);
    });
  });

  group('弹窗日期边界、防重入与隐私拦截', () {
    testWidgets('#2 编辑 2028 年及 1999 年账目打开日期选择器不抛断言异常', (tester) async {
      final store = LedgerStore.inMemory();
      final controller = LedgerController(store, now: now);
      final futureEntry = LedgerEntry(
        id: 1,
        occurredAt: DateTime(2028, 6, 15, 12),
        direction: EntryDirection.expense,
        amountCents: 5000,
        category: '餐饮',
        account: '微信',
        merchant: '远期账目',
        note: '',
        source: 'manual',
        createdAt: now,
        updatedAt: now,
      );
      store.insert(futureEntry);
      controller.refresh();

      await tester.pumpWidget(
        _wrap(
          EntryForm(
            key: const ValueKey('entry-future'),
            controller: controller,
            entry: futureEntry,
          ),
        ),
      );
      final futureDateRow = find.textContaining('2028年6月15日');
      await tester.ensureVisible(futureDateRow);
      await tester.pumpAndSettle();
      await tester.tap(futureDateRow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      final pastEntry = futureEntry.copyWith(
        id: 2,
        occurredAt: DateTime(1999, 1, 1, 12),
      );
      await tester.pumpWidget(
        _wrap(
          EntryForm(
            key: const ValueKey('entry-past'),
            controller: controller,
            entry: pastEntry,
          ),
        ),
      );
      final pastDateRow = find.textContaining('1999年1月1日');
      await tester.ensureVisible(pastDateRow);
      await tester.pumpAndSettle();
      await tester.tap(pastDateRow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets('#11 EntryForm 连续点击保存只写入 1 笔账目', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      var savedCalls = 0;

      await tester.pumpWidget(
        _wrap(
          EntryForm(
            controller: controller,
            onSaved: () => savedCalls++,
          ),
        ),
      );
      await tester.enterText(find.byType(TextField).first, '25');
      await tester.pump();

      final btn = find.widgetWithText(FilledButton, '记下 支出');
      final onPressed = tester.widget<FilledButton>(btn).onPressed!;
      onPressed();
      onPressed();
      await tester.pump();

      expect(controller.totalCount, 1);
      expect(savedCalls, 1);
    });

    testWidgets('#11 RecurringBillSheet 连续点击保存只新增 1 条计划', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showRecurringBillSheet(context, controller),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('recurring-title-input')), '会员');
      await tester.enterText(find.byKey(const Key('recurring-amount-input')), '18');
      await tester.pump();

      final btn = find.byKey(const Key('recurring-save-btn'));
      final onPressed = tester.widget<FilledButton>(btn).onPressed!;
      onPressed();
      onPressed();
      await tester.pumpAndSettle();

      expect(controller.recurringRules.length, 1);
    });

    testWidgets('#4 隐藏金额时设置页拦截导入、恢复、清空且不误清账本', (tester) async {
      final driver = _FakeAuthDriver(PrivacyAuthOutcome.canceled);
      PrivacyLockService.setDriverForTest(driver);

      final controller = _seedController(now: now);
      controller.setAmountsHidden(true);
      final beforeCount = controller.totalCount;

      await tester.pumpWidget(_wrap(SettingsPage(controller: controller)));
      await tester.pumpAndSettle();

      // 1. 导入账单被拦截，未进入 ImportPage
      await tester.tap(find.text('导入微信 / 支付宝账单'));
      await tester.pumpAndSettle();
      expect(find.byType(ImportPage), findsNothing);
      expect(driver.reasons.last, contains('导入'));

      // 2. 从备份恢复被拦截
      final restoreRow = find.text('从备份恢复');
      await tester.ensureVisible(restoreRow);
      await tester.pumpAndSettle();
      await tester.tap(restoreRow);
      await tester.pumpAndSettle();
      expect(driver.reasons.last, contains('恢复'));

      // 3. 清空所有账目被拦截，账本未清空且未弹出确认框
      final clearRow = find.text('清空所有账目');
      await tester.ensureVisible(clearRow);
      await tester.pumpAndSettle();
      await tester.tap(clearRow);
      await tester.pumpAndSettle();
      expect(find.text('全部删除'), findsNothing);
      expect(driver.reasons.last, contains('清空'));
      expect(controller.totalCount, beforeCount);
    });
  });
}
