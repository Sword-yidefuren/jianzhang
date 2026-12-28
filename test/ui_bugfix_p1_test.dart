import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/voice_service.dart';
import 'package:jianzhang/ui/pages/month_ledger_page.dart';
import 'package:jianzhang/ui/pages/recurring_bills_page.dart';
import 'package:jianzhang/ui/theme.dart';
import 'package:jianzhang/ui/widgets/inline_calendar.dart';
import 'package:jianzhang/ui/widgets/quick_entry.dart';
import 'package:jianzhang/ui/widgets/timeline_ruler.dart';

class _FakeVoiceEngine implements VoiceEngine {
  void Function(String)? status;
  void Function(String)? error;
  void Function(String, bool)? result;
  int canceled = 0;
  int stopped = 0;

  @override
  Future<bool> initialize({
    required void Function(String) onStatus,
    required void Function(String) onError,
  }) async {
    status = onStatus;
    error = onError;
    return true;
  }

  @override
  Future<void> listen({
    required bool onDevice,
    required void Function(String, bool) onResult,
  }) async {
    result = onResult;
    status?.call('listening');
  }

  @override
  Future<void> stop() async {
    stopped++;
  }

  @override
  Future<void> cancel() async {
    canceled++;
  }
}

void main() {
  test('AppTheme.current 使用不可变 AppPalette，不受全局 AppColors 污染', () {
    AppColors.apply(Brightness.dark);
    final lightTheme = AppTheme.current(Brightness.light);
    expect(lightTheme.brightness, Brightness.light);
    expect(lightTheme.scaffoldBackgroundColor, AppPalette.light.paper);
    expect(lightTheme.colorScheme.onSurface, AppPalette.light.ink);
    expect(lightTheme.colorScheme.onError, const Color(0xFFF4F3EE));

    AppColors.apply(Brightness.light);
    final darkTheme = AppTheme.current(Brightness.dark);
    expect(darkTheme.brightness, Brightness.dark);
    expect(darkTheme.scaffoldBackgroundColor, AppPalette.dark.paper);
    expect(darkTheme.colorScheme.onSurface, AppPalette.dark.ink);
    expect(darkTheme.colorScheme.onError, const Color(0xFF202520));
  });

  testWidgets('跟随系统切换深浅色时二级页面 MonthLedgerPage 自动重绘', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 12, 28));
    addTearDown(store.close);
    addTearDown(controller.dispose);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(JianzhangApp(controller: controller));
    await tester.pumpAndSettle();

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MonthLedgerPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    var appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, AppPalette.light.paper);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();

    appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, AppPalette.dark.paper);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TimelineRuler 支持 2019 年日期且连点切换不误触发中间日回调', (tester) async {
    final selected = <DateTime>[];
    var current = DateTime(2019, 12, 20);

    Widget buildRuler(DateTime day) => MaterialApp(
      home: Scaffold(
        body: TimelineRuler(
          selectedDay: day,
          today: DateTime(2026, 12, 28),
          activeDaysForMonth: (_) => const {},
          onSelectDay: selected.add,
          onTapActiveDay: () {},
        ),
      ),
    );

    await tester.pumpWidget(buildRuler(current));
    await tester.pumpAndSettle();
    final pageView = tester.widget<PageView>(
      find.byKey(const Key('timeline-ruler-pages')),
    );
    final controller = pageView.controller!;
    final expected2019 = DateTime.utc(2019, 12, 20)
        .difference(DateTime.utc(2000, 1, 1))
        .inDays;
    expect(controller.page?.round(), expected2019);

    // 连续触发两次 14 天内的动画切换，验证旧动画取消不会放行中间日回调。
    current = DateTime(2019, 12, 28);
    await tester.pumpWidget(buildRuler(current));
    await tester.pump(const Duration(milliseconds: 50));

    current = DateTime(2019, 12, 18);
    await tester.pumpWidget(buildRuler(current));
    await tester.pumpAndSettle();

    expect(selected, isEmpty);
    expect(
      controller.page?.round(),
      DateTime.utc(2019, 12, 18).difference(DateTime.utc(2000, 1, 1)).inDays,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('InlineMonthCalendar 在外部跨月选日后同步 _viewMonth', (tester) async {
    Widget buildCalendar(DateTime day) => MaterialApp(
      home: Scaffold(
        body: InlineMonthCalendar(
          selectedDay: day,
          today: DateTime(2026, 12, 28),
          activeDaysForMonth: (_) => const {},
          onPickDay: (_) {},
          onCollapse: () {},
        ),
      ),
    );

    await tester.pumpWidget(buildCalendar(DateTime(2026, 10, 15)));
    expect(find.text('2026年10月'), findsOneWidget);

    await tester.pumpWidget(buildCalendar(DateTime(2026, 12, 28)));
    await tester.pump();
    expect(find.text('2026年12月'), findsOneWidget);
    expect(find.text('2026年10月'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QuickEntry 语音完成后释放所有权，后续其他会话不覆盖文本框', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 12, 28));
    addTearDown(store.close);
    addTearDown(controller.dispose);
    final engine = _FakeVoiceEngine();
    final voice = VoiceService(engine: engine, beforeStart: () async {});
    addTearDown(voice.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickEntry(controller: controller, voiceService: voice),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('voice-button')));
    await tester.pump();
    await tester.pump(Duration.zero);
    expect(engine.result, isNotNull);
    engine.result!.call('午饭 25 微信', true);
    await tester.pump();

    final fieldBefore = tester.widget<TextField>(
      find.byKey(const Key('quick-entry-input')),
    );
    expect(fieldBefore.controller!.text, '午饭 25 微信');

    // 模拟另一个入口启动并完成新语音会话，旧 QuickEntry 不应被覆盖。
    await voice.start();
    engine.result?.call('别人说的 999', true);
    await tester.pump();

    final fieldAfter = tester.widget<TextField>(
      find.byKey(const Key('quick-entry-input')),
    );
    expect(fieldAfter.controller!.text, '午饭 25 微信');

    // 即使新会话仍在活跃，卸载旧 QuickEntry 也不应误 cancel。
    await voice.start();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(engine.canceled, 0);
  });

  testWidgets('QuickEntry 麦克风长按遇 PointerCancel 自动取消不卡死', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 12, 28));
    addTearDown(store.close);
    addTearDown(controller.dispose);
    final engine = _FakeVoiceEngine();
    final voice = VoiceService(engine: engine);
    addTearDown(voice.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickEntry(controller: controller, voiceService: voice),
        ),
      ),
    );

    final micCenter = tester.getCenter(find.byKey(const Key('voice-button')));
    final gesture = await tester.startGesture(micCenter);
    await tester.pump(const Duration(milliseconds: 700));
    expect(voice.busy, isTrue);

    await gesture.cancel();
    await tester.pump();
    expect(voice.busy, isFalse);
    expect(engine.canceled, 1);
  });

  testWidgets('RecurringBillsPage 近期未核对展示上月逾期未付账单', (tester) async {
    final today = dateOnly(DateTime.now());
    final lastMonthDue = monthStart(today).subtract(const Duration(days: 1));
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: today);
    addTearDown(store.close);
    addTearDown(controller.dispose);
    controller.addRecurringRule(
      RecurringRule(
        title: '上月逾期宽带',
        amountCents: 9900,
        category: '居住',
        account: '银行卡',
        frequency: RecurringFrequency.once,
        dayOfMonth: lastMonthDue.day,
        startDate: lastMonthDue,
        createdAt: lastMonthDue,
        updatedAt: lastMonthDue,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RecurringBillsPage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('近期未核对'), findsOneWidget);
    // 同时出现在「近期未核对」卡片和「全部计划规则」列表。
    expect(find.text('上月逾期宽带'), findsNWidgets(2));
    expect(find.text('记为实付'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('JianzhangApp resumed 时调用 controller.handleAppResumed', (
    tester,
  ) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: DateTime(2026, 1, 1));
    addTearDown(store.close);
    addTearDown(controller.dispose);
    await tester.pumpWidget(JianzhangApp(controller: controller));
    await tester.pumpAndSettle();

    final revBefore = controller.revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(controller.revision, revBefore + 1);
    expect(tester.takeException(), isNull);
  });
}
