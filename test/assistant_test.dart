import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/ledger_assistant.dart';
import 'package:jianzhang/state/ledger_controller.dart';

LedgerController _seed({DateTime? now}) {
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

  // 12 月（以 2026-12-21 周一为基准）
  add(DateTime(2026, 12, 21, 12), 2740, EntryDirection.expense, '餐饮', '午餐牛肉饭');
  add(DateTime(2026, 12, 21, 8), 400, EntryDirection.expense, '交通', '地铁');
  add(DateTime(2026, 12, 20, 16), 9600, EntryDirection.expense, '学习', '书店设计年鉴');
  add(DateTime(2026, 12, 20, 9), 3500, EntryDirection.expense, '交通', '公交卡充值');
  add(DateTime(2026, 12, 19, 19), 12800, EntryDirection.expense, '餐饮', '周末聚餐');
  add(DateTime(2026, 12, 18, 12), 4600, EntryDirection.expense, '餐饮', '简餐');
  add(DateTime(2026, 12, 18, 20), 2000, EntryDirection.expense, '娱乐', '电影票');
  add(DateTime(2026, 12, 14, 16), 21400, EntryDirection.expense, '学习', '线上课程');
  add(DateTime(2026, 12, 2, 9), 39000, EntryDirection.expense, '居住', '房租分摊');
  add(DateTime(2026, 12, 1, 8), 200000, EntryDirection.income, '工资', '工资');

  // 11 月
  add(DateTime(2026, 11, 20, 9), 16000, EntryDirection.expense, '交通', '月票');
  add(DateTime(2026, 11, 9, 9), 39000, EntryDirection.expense, '居住', '房租分摊');
  add(DateTime(2026, 11, 4, 9), 180000, EntryDirection.income, '工资', '工资');

  return LedgerController(store, now: base)..setMonthGoal(80000);
}

void main() {
  final now = DateTime(2026, 12, 21, 12);

  group('LedgerAssistant 规则引擎', () {
    test('常规查账、分类别名、口语中文数字与澄清', () {
      final controller = _seed(now: now);

      final y = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '昨天花了多少',
        now: now,
      );
      expect(y.items.length, 2);
      expect(y.text, contains('¥131'));
      expect(y.text, contains('书店设计年鉴'));

      final fri = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '上周五吃了啥',
        now: now,
      );
      expect(fri.items.length, 1);
      expect(fri.items.first.merchant, '简餐');

      final book = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '书店',
        now: now,
      );
      expect(book.items.length, 1);
      expect(book.items.first.occurredAt.day, 20);

      final nov = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '11月花了多少',
        now: now,
      );
      expect(nov.text, contains('¥550'));
      expect(nov.text, contains('¥1,800'));

      final maxEntry = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月最贵的一笔',
        now: now,
      );
      expect(maxEntry.text, contains('房租分摊'));
      expect(maxEntry.text, contains('¥390'));

      final gtSpoken = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '本月超过一百的',
        now: now,
      );
      expect(gtSpoken.items.length, 3);

      final clarify = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '那上个月呢',
        prevRange: y.resolvedRange,
        now: now,
      );
      expect(clarify.clarifyOptions, isNotNull);
      expect(clarify.clarifyOptions!.length, 2);
      expect(clarify.clarifyOptions!.first.label, '11月20日');
      expect(clarify.clarifyOptions!.last.label, '整个11月');
    });

    test('存钱预测、消费总结、日均、环比与非刚需试算', () {
      final controller = _seed(now: now);

      final neUnset = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '买个50元的东西超非刚需了吗',
        now: now,
      );
      expect(neUnset.text, contains('还没有设置总资产'));

      controller.setTotalAssets(1000000, asOf: now);
      final neSet = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '买个50元的东西超非刚需了吗',
        now: now,
      );
      expect(neSet.text, contains('¥300'));
      expect(neSet.text, contains('¥20'));

      final save = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '我这个月最后能存多少钱',
        now: now,
      );
      expect(save.text, contains('当前结余'));
      expect(save.text, contains('目标'));

      final summary = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '这个月消费怎么样',
        now: now,
      );
      expect(summary.text, contains('共支出'));
      expect(summary.text, contains('当前结余'));

      final avg = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '日均花多少',
        now: now,
      );
      expect(avg.text, contains('已统计 21 天'));

      final compare = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '比上个月多花了多少',
        now: now,
      );
      expect(compare.text, contains('比11月'));

      // 自定义非刚需分类包含「旅行」后，助手按新分类统计
      controller.addManual(
        occurredAt: DateTime(2026, 12, 16, 10),
        direction: EntryDirection.expense,
        amountCents: 10000,
        category: '旅行',
        account: '微信',
        merchant: '民宿',
      );
      controller.setNonEssentialCategories({'人情', '娱乐', '旅行'});
      final customNe = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '这个月非刚需花了多少',
        now: now,
      );
      expect(customNe.items.any((e) => e.category == '旅行'), isTrue);
      expect(customNe.text, contains('¥120'));
    });

    test('记账句只返回确认草稿且绝不自动入账', () {
      final controller = _seed(now: now);
      final before = controller.totalCount;

      final draft = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '午饭 二十五块五',
        now: now,
      );
      expect(draft.recordDraft, isNotNull);
      expect(draft.recordDraft!.amountCents, 2550);
      expect(controller.totalCount, before);
    });

    test('隐藏金额时彻底阻断任何账目信息输出', () {
      final controller = _seed(now: now)..setAmountsHidden(true);

      final blocked = LedgerAssistant.answer(
        controller: controller,
        rawQuery: '昨天花了多少',
        now: now,
      );
      expect(blocked.lockedBlocked, isTrue);
      expect(blocked.items, isEmpty);
      expect(blocked.text, isNot(contains('书店')));
      expect(blocked.text, isNot(contains('131')));
    });
  });

  group('素纸鹤悬浮入口与聊天式小助手 UI', () {
    testWidgets('首页可见素纸鹤，打开小助手问答并跳转时间轴，隐藏模式阻断输入', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _seed(now: now);
      await tester.pumpWidget(JianzhangApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('b2-assistant-fab')), findsOneWidget);
      await tester.tap(find.byKey(const Key('b2-assistant-fab')));
      await tester.pumpAndSettle();
      expect(find.text('想找哪一笔？'), findsOneWidget);
      expect(find.text('本机查账 · 不联网 · 不擅自写账'), findsNothing);
      expect(find.text('买个50元的东西超非刚需了吗'), findsNothing);

      await tester.enterText(find.byKey(const Key('assistant-input')), '书店');
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();
      expect(find.text('书店设计年鉴'), findsOneWidget);

      await tester.tap(find.text('在时间轴上看'));
      await tester.pumpAndSettle();
      expect(controller.selectedDay.day, 20);

      // 开启隐藏后小助手完全不输出历史也不允许输入
      controller.setAmountsHidden(true);
      await tester.tap(find.byKey(const Key('b2-assistant-fab')));
      await tester.pumpAndSettle();
      expect(find.text('金额已隐藏'), findsOneWidget);
      expect(find.text('书店设计年鉴'), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(const Key('assistant-input'))).enabled,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('390px 1.5倍字号下打开小助手无溢出', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final controller = _seed(now: now);
      await tester.pumpWidget(JianzhangApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('b2-assistant-fab')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
