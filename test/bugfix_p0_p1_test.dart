import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/quick_parser.dart';
import 'package:jianzhang/domain/recurring_schedule.dart';
import 'package:jianzhang/domain/spoken_money.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/voice_service.dart';

class _DelayedVoiceEngine implements VoiceEngine {
  void Function(String)? onStatus;
  void Function(String)? onError;
  void Function(String, bool)? onResult;
  Completer<void>? cancelCompleter;
  bool emitListeningOnStart = false;

  @override
  Future<bool> initialize({
    required void Function(String) onStatus,
    required void Function(String) onError,
  }) async {
    this.onStatus = onStatus;
    this.onError = onError;
    return true;
  }

  @override
  Future<void> listen({
    required bool onDevice,
    required void Function(String, bool) onResult,
  }) async {
    this.onResult = onResult;
    if (emitListeningOnStart) {
      onStatus?.call('listening');
    }
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    if (cancelCompleter != null) {
      await cancelCompleter!.future;
    }
  }
}

void main() {
  test('#1 固定月收入停用后再开启只补当月，不回填停用期间月份', () {
    final store = LedgerStore.inMemory();
    final now = DateTime.now();
    final currentMonth = monthStart(now);
    final sixMonthsAgo = addMonths(currentMonth, -6);
    final fiveMonthsAgo = addMonths(currentMonth, -5);
    String ym(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

    // 模拟 6 个月前启用、5 个月前停用
    store.writeSetting('salary.enabled', '0');
    store.writeSetting('salary.cents', '800000');
    store.writeSetting('salary.startMonth', ym(sixMonthsAgo));
    store.writeSetting('salary.lastMonth', ym(fiveMonthsAgo));

    final controller = LedgerController(store, now: now);
    addTearDown(controller.dispose);
    expect(store.totalCount(), 0);

    controller.saveSalarySettings(enabled: true, cents: 800000);
    final entries = store
        .allEntries()
        .where((e) => e.source == 'auto_salary')
        .toList();
    expect(entries.length, 1);
    expect(entries.single.externalId, 'auto-salary:${ym(currentMonth)}');
  });

  test('#6 handleAppResumed 跨日触发刷新并按新日期重算逾期状态', () {
    final store = LedgerStore.inMemory();
    final today = DateTime.now();
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final controller = LedgerController(store, now: yesterday);
    addTearDown(controller.dispose);

    final ruleId = controller.addRecurringRule(
      RecurringRule(
        title: '房租',
        amountCents: 250000,
        category: '居住',
        account: '银行卡',
        frequency: RecurringFrequency.monthly,
        dayOfMonth: yesterday.day,
        startDate: DateTime(yesterday.year, yesterday.month, 1),
        active: true,
        createdAt: yesterday,
        updatedAt: yesterday,
      ),
    );
    expect(ruleId, greaterThan(0));

    final revBefore = controller.revision;
    controller.handleAppResumed(now: yesterday);
    expect(controller.revision, revBefore); // 同一天不重复刷新

    controller.handleAppResumed(now: today);
    expect(controller.revision, revBefore + 1); // 跨日触发刷新

    final plans = controller.plannedBillsForMonth(today);
    final matched = plans.where((p) => p.rule.id == ruleId).toList();
    expect(matched, isNotEmpty);
    if (isSameMonth(yesterday, today)) {
      expect(matched.single.status, PlannedBillStatus.overdue);
    }
  });

  test('#8 addParsed 与 addManual 跨月新增同步更新 selectedDay', () {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 12, 28));
    addTearDown(controller.dispose);

    final parsed = QuickParser.parse(
      '11月3日 午饭 25元',
      now: DateTime(2026, 12, 28),
    )!;
    controller.addParsed(parsed);
    expect(controller.selectedMonth, DateTime(2026, 11));
    expect(controller.selectedDay, DateTime(2026, 11, 3));

    controller.addManual(
      occurredAt: DateTime(2026, 9, 15, 18),
      direction: EntryDirection.expense,
      amountCents: 3000,
      category: '餐饮',
      account: '微信',
    );
    expect(controller.selectedMonth, DateTime(2026, 9));
    expect(controller.selectedDay, DateTime(2026, 9, 15));
  });

  test('#12 VoiceService 部分结果推进 listening 且忽略取消中迟到回调', () async {
    final engine = _DelayedVoiceEngine();
    final voice = VoiceService(
      engine: engine,
      beforeStart: () async {},
    );
    addTearDown(voice.dispose);

    await voice.start();
    expect(voice.phase, VoicePhase.preparing);

    // 平台先推送非空部分结果而未发 listening 状态，也应推进到 listening
    engine.onResult!('午饭', false);
    expect(voice.phase, VoicePhase.listening);
    expect(voice.transcript, '午饭');

    // 取消过程中迟到的 onStatus/onError 不应污染状态
    engine.cancelCompleter = Completer<void>();
    final cancelFuture = voice.cancel();
    final nextStart = voice.start();
    await Future<void>.delayed(Duration.zero);
    expect(voice.phase, VoicePhase.preparing);

    engine.onStatus!('listening');
    engine.onError!('error_network');
    expect(voice.phase, VoicePhase.preparing);

    engine.cancelCompleter!.complete();
    await cancelFuture;
    await nextStart;
    expect(voice.phase, VoicePhase.preparing);
    engine.onStatus!('listening');
    expect(voice.phase, VoicePhase.listening);
  });

  test('#13 normalizeSpokenMoney 不吞后续量词和日期', () {
    expect(normalizeSpokenMoney('二十块三个人'), '20元三个人');
    expect(normalizeSpokenMoney('十块两杯奶茶'), '10元两杯奶茶');
    expect(normalizeSpokenMoney('50块10号 午饭'), '50元10号 午饭');
    expect(normalizeSpokenMoney('50块2026年'), '50元2026年');
    expect(normalizeSpokenMoney('午饭三块六'), '午饭3.6元');
    expect(normalizeSpokenMoney('午饭三块六五'), '午饭3.65元');
    expect(normalizeSpokenMoney('午饭两块五分'), '午饭2.05元');

    final parsed = QuickParser.parse(
      '50块10号 午饭',
      now: DateTime(2026, 12, 20),
    );
    expect(parsed, isNotNull);
    expect(parsed!.amountCents, 5000);
    expect(parsed.occurredAt.day, 10);
  });

  test('#14 QuickParser 拒绝非法日历日并保留显式 HH:mm', () {
    final now = DateTime(2026, 3, 10, 10, 0);
    expect(QuickParser.parse('2月30日 午饭 25元', now: now), isNull);
    expect(QuickParser.parse('2026-02-30 咖啡 20元', now: now), isNull);
    expect(QuickParser.parse('31号 房租 2000', now: now), isNull); // 2月无31号
    expect(QuickParser.parse('2/30 午饭 25', now: now), isNull);

    final yesterdayTimed = QuickParser.parse('昨天 18:30 晚饭 45元', now: now)!;
    expect(yesterdayTimed.occurredAt, DateTime(2026, 3, 9, 18, 30));

    final mdTimed = QuickParser.parse('2月14日 20:15 礼物 199元', now: now)!;
    expect(mdTimed.occurredAt, DateTime(2026, 2, 14, 20, 15));

    final dayTimed = QuickParser.parse('5号 08:40 地铁 6元', now: now)!;
    expect(dayTimed.occurredAt, DateTime(2026, 3, 5, 8, 40));

    final yesterdayDefault = QuickParser.parse('昨天 晚饭 45元', now: now)!;
    expect(yesterdayDefault.occurredAt, DateTime(2026, 3, 9, 12, 0));
  });

  test('#16 parseBillDate 支持无前导零日期且将 UTC 转为本地时间', () {
    expect(parseBillDate('2026/1/5 9:05:00'), DateTime(2026, 1, 5, 9, 5, 0));
    expect(parseBillDate('2026-5-1'), DateTime(2026, 5, 1, 0, 0, 0));
    expect(parseBillDate('2026-2-30 12:00:00'), isNull);
    expect(parseBillDate('2026-1-5 25:00:00'), isNull);

    final utcParsed = parseBillDate('2026-01-05T12:00:00Z');
    expect(utcParsed, isNotNull);
    expect(utcParsed!.isUtc, isFalse);
    expect(utcParsed, DateTime.utc(2026, 1, 5, 12).toLocal());
  });

  test('#17 恢复无 settings 旧备份后修正越界 anchorEntryId', () {
    final store = LedgerStore.inMemory();
    store.writeSetting('assets.baseCents', '1000000');
    store.writeSetting('assets.anchorEntryId', '50');
    store.writeSetting('assets.anchorAt', DateTime(2026, 12, 1).toIso8601String());
    store.writeSetting('assets.anchorDate', '2026-12-01');
    store.writeSetting('assets.updatedDate', '2026-12-01');

    final controller = LedgerController(store, now: DateTime(2026, 12, 20));
    addTearDown(controller.dispose);

    // 数据库为空，maxEntryId=0，越界的 50 应被修正为 0
    expect(store.readSetting('assets.anchorEntryId'), '0');

    controller.addManual(
      occurredAt: DateTime(2026, 12, 20, 10),
      direction: EntryDirection.income,
      amountCents: 20000,
      category: '奖金',
      account: '银行卡',
    );
    expect(controller.assetsDeltaCents, 20000);
    expect(controller.totalAssetsCents, 1020000);
  });

  test('#18 RecurringSchedule.nextUpcoming 跨月保留上月逾期未付账单', () {
    final now = DateTime(2026, 12, 2);
    final rule = RecurringRule(
      id: 1,
      title: '物业费',
      amountCents: 30000,
      category: '居住',
      account: '银行卡',
      frequency: RecurringFrequency.monthly,
      dayOfMonth: 28,
      startDate: DateTime(2026, 11, 1),
      active: true,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );
    final next = RecurringSchedule.nextUpcoming(
      rules: [rule],
      records: const [],
      today: now,
    );
    expect(next, isNotNull);
    expect(next!.dueDate, DateTime(2026, 11, 28));
    expect(next.status, PlannedBillStatus.overdue);
  });
}
