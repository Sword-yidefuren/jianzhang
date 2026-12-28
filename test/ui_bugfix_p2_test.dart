import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/voice_service.dart';
import 'package:jianzhang/ui/pages/savings_page.dart';
import 'package:jianzhang/ui/pages/stats_page.dart';
import 'package:jianzhang/ui/theme.dart';
import 'package:jianzhang/ui/widgets/components.dart';
import 'package:jianzhang/ui/widgets/quick_entry.dart';
import 'package:jianzhang/ui/widgets/trend_chart.dart';

class _FakeVoiceEngine implements VoiceEngine {
  void Function(String)? status;
  void Function(String)? error;
  void Function(String, bool)? result;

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
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}
}

void main() {
  testWidgets('AppShell 跨 920px 断点切换宽窄布局保留 Tab State', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store);
    addTearDown(store.close);
    addTearDown(controller.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    await tester.pumpWidget(JianzhangApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('统计').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('年'));
    await tester.pumpAndSettle();
    expect(find.text('全年趋势'), findsOneWidget);

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(find.text('全年趋势'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StatsPage 非当前月显示当月支出且 320px 1.5x 字号不溢出', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store);
    addTearDown(store.close);
    addTearDown(controller.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    controller.shiftMonth(-1);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StatsPage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当月支出'), findsOneWidget);
    expect(find.text('本月支出'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SavingsPage 总资产弹窗非法或超限显示 errorText 且正常保存无异常', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store);
    addTearDown(store.close);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SavingsPage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final editAssetsBtn = find.byKey(const Key('edit-total-assets'));
    await tester.scrollUntilVisible(
      editAssetsBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(editAssetsBtn);
    await tester.pumpAndSettle();
    await tester.tap(editAssetsBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '999999999999');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 亿元'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(controller.totalAssetsCents, 500000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EntryTile 隐藏金额时收入颜色统一为 ink 不泄露绿色', (tester) async {
    AppColors.apply(Brightness.light);
    final now = DateTime(2026, 12, 28, 12);
    final incomeEntry = LedgerEntry(
      id: 1,
      occurredAt: now,
      direction: EntryDirection.income,
      amountCents: 100000,
      category: '工资',
      account: '银行卡',
      merchant: '',
      note: '',
      source: 'manual',
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EntryTile(entry: incomeEntry, hideAmount: true)),
      ),
    );
    await tester.pumpAndSettle();

    final maskText = tester.widget<Text>(find.text('••••'));
    expect(maskText.style?.color, AppColors.ink);
    expect(maskText.style?.color, isNot(AppColors.income));
  });

  testWidgets('QuickEntry 空输入框聚焦后允许长按粘贴且不劫持为语音', (tester) async {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store);
    addTearDown(store.close);
    addTearDown(controller.dispose);
    final voice = VoiceService(
      engine: _FakeVoiceEngine(),
      beforeStart: () async {},
    );
    addTearDown(voice.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickEntry(controller: controller, voiceService: voice),
        ),
      ),
    );

    final fieldFinder = find.byKey(const Key('quick-entry-input'));
    await tester.tapAt(tester.getCenter(fieldFinder));
    await tester.pump();
    final field = tester.widget<TextField>(fieldFinder);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.enableInteractiveSelection, isTrue);

    final gesture = await tester.startGesture(tester.getCenter(fieldFinder));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pump();
    expect(voice.busy, isFalse);
  });

  testWidgets('TrendChart 首柱大额选中与 MetricCell 窄宽大额不溢出', (tester) async {
    final data = [
      for (var m = 1; m <= 12; m++)
        MonthTotal(
          month: DateTime(2026, m),
          expenseCents: m == 1 ? 99999999900 : 12000,
          incomeCents: 0,
        ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 320,
                child: TrendChart(
                  data: data,
                  direction: EntryDirection.expense,
                  selectedMonth: DateTime(2026, 1),
                ),
              ),
              const SizedBox(
                width: 90,
                child: MetricCell(label: '最大单笔', value: '¥999,999,999.99'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
