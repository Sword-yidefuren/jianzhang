import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/privacy_lock_service.dart';
import 'package:local_auth/local_auth.dart';

class _FakePrivacyAuthDriver implements PrivacyAuthDriver {
  _FakePrivacyAuthDriver(this.outcome);

  PrivacyAuthOutcome outcome;
  int calls = 0;

  @override
  Future<PrivacyAuthOutcome> authenticate({
    required String localizedReason,
  }) async {
    calls += 1;
    return outcome;
  }
}

LedgerController _seedController() {
  final store = LedgerStore.inMemory();
  final today = dateOnly(DateTime.now());
  store.insert(
    LedgerEntry(
      occurredAt: today,
      direction: EntryDirection.expense,
      amountCents: 3500,
      category: '餐饮',
      account: '微信',
      merchant: '午餐',
      note: '',
      source: 'manual',
      createdAt: today,
      updatedAt: today,
    ),
  );
  return LedgerController(store, now: today)..setAmountsHidden(true);
}

Future<void> _pumpHome(
  WidgetTester tester,
  LedgerController controller,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(JianzhangApp(controller: controller));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(PrivacyLockService.resetForTest);

  test('mapLocalAuthExceptionCode 正确映射锁定、不可用与取消状态', () {
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.temporaryLockout),
      PrivacyAuthOutcome.lockedOut,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.biometricLockout),
      PrivacyAuthOutcome.lockedOut,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.noCredentialsSet),
      PrivacyAuthOutcome.unavailable,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.noBiometricsEnrolled),
      PrivacyAuthOutcome.unavailable,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.noBiometricHardware),
      PrivacyAuthOutcome.unavailable,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.userCanceled),
      PrivacyAuthOutcome.canceled,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.authInProgress),
      PrivacyAuthOutcome.canceled,
    );
    expect(
      mapLocalAuthExceptionCode(LocalAuthExceptionCode.deviceError),
      PrivacyAuthOutcome.canceled,
    );
  });

  testWidgets('系统验证通过时直接恢复显示金额，不弹确认框', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.authenticated);
    PrivacyLockService.setDriverForTest(driver);
    final controller = _seedController();
    await _pumpHome(tester, controller);

    expect(controller.amountsHidden, isTrue);
    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(driver.calls, 1);
    expect(controller.amountsHidden, isFalse);
    expect(find.text('恢复显示金额？'), findsNothing);
    expect(find.text('¥35'), findsWidgets);
  });

  testWidgets('系统验证取消时保持隐藏且不弹出降级弹窗', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.canceled);
    PrivacyLockService.setDriverForTest(driver);
    final controller = _seedController();
    await _pumpHome(tester, controller);

    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(driver.calls, 1);
    expect(controller.amountsHidden, isTrue);
    expect(find.text('恢复显示金额？'), findsNothing);
    expect(find.textContaining('¥'), findsNothing);
  });

  testWidgets('验证尝试过多被锁定时保持隐藏并提示稍后再试', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.lockedOut);
    PrivacyLockService.setDriverForTest(driver);
    final controller = _seedController();
    await _pumpHome(tester, controller);

    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();

    expect(driver.calls, 1);
    expect(controller.amountsHidden, isTrue);
    expect(find.text('验证尝试次数过多，请稍后再试'), findsOneWidget);
    expect(find.text('恢复显示金额？'), findsNothing);
  });

  testWidgets('设备未启用系统验证时回退确认弹窗', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.unavailable);
    PrivacyLockService.setDriverForTest(driver);
    final controller = _seedController();
    await _pumpHome(tester, controller);

    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('恢复显示金额？'), findsOneWidget);

    await tester.tap(find.text('保持隐藏'));
    await tester.pumpAndSettle();
    expect(controller.amountsHidden, isTrue);

    await tester.tap(find.byKey(const Key('b2-privacy-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示金额'));
    await tester.pumpAndSettle();
    expect(controller.amountsHidden, isFalse);
    expect(driver.calls, 2);
  });

  testWidgets('小助手锁屏视图支持验证解锁，取消时仍完全阻断', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.canceled);
    PrivacyLockService.setDriverForTest(driver);
    final controller = _seedController();
    await _pumpHome(tester, controller);

    await tester.tap(find.byKey(const Key('b2-assistant-fab')));
    await tester.pumpAndSettle();
    expect(find.text('金额已隐藏'), findsOneWidget);
    expect(find.byKey(const Key('assistant-unlock-btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-unlock-btn')));
    await tester.pumpAndSettle();
    expect(driver.calls, 1);
    expect(controller.amountsHidden, isTrue);
    expect(find.text('金额已隐藏'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('assistant-input'))).enabled,
      isFalse,
    );

    driver.outcome = PrivacyAuthOutcome.authenticated;
    await tester.tap(find.byKey(const Key('assistant-unlock-btn')));
    await tester.pumpAndSettle();
    expect(driver.calls, 2);
    expect(controller.amountsHidden, isFalse);
    expect(find.text('想找哪一笔？'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(const Key('assistant-input'))).enabled,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('隐藏金额下编辑预填金额的弹窗均须验证，取消不泄露，通过不解除全局隐藏', (tester) async {
    final driver = _FakePrivacyAuthDriver(PrivacyAuthOutcome.canceled);
    PrivacyLockService.setDriverForTest(driver);
    final today = dateOnly(DateTime.now());
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: today);
    controller.addManual(
      occurredAt: today,
      direction: EntryDirection.expense,
      amountCents: 3500,
      category: '餐饮',
      account: '微信',
      merchant: '午餐牛肉面',
    );
    controller.saveSalarySettings(enabled: true, cents: 1000000);
    controller.setTotalAssets(800000, asOf: today);
    controller.setMonthGoal(300000);
    controller.addRecurringRule(
      RecurringRule(
        title: '视频年费',
        amountCents: 9800,
        category: '娱乐',
        account: '微信',
        frequency: RecurringFrequency.once,
        dayOfMonth: today.day,
        startDate: today,
        active: true,
        createdAt: today,
        updatedAt: today,
      ),
    );
    controller.setAmountsHidden(true);

    await _pumpHome(tester, controller);

    // 1. 首页明细里点击已有账目：取消验证不打开编辑框，不泄露 35
    await tester.tap(find.byKey(const Key('b2-summary-hit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('午餐牛肉面'));
    await tester.pumpAndSettle();
    expect(find.textContaining('35'), findsNothing);
    expect(controller.amountsHidden, isTrue);

    // 2. 明细里点击「记为实付」：取消验证不打开弹窗，不泄露 98
    await tester.tap(find.text('记为实付'));
    await tester.pumpAndSettle();
    expect(find.textContaining('98'), findsNothing);
    expect(find.text('确认记账'), findsNothing);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    // 3. 首页打开「周期与待扣」点击已有规则：取消验证不打开编辑框，不泄露 98
    await tester.tap(find.byKey(const Key('b2-next-planned-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视频年费').last);
    await tester.pumpAndSettle();
    expect(find.text('编辑计划'), findsNothing);
    expect(find.textContaining('98'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    // 4. 「设置」页点击「固定月收入」：取消验证不打开弹窗，不泄露 10000
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('固定月收入'));
    await tester.pumpAndSettle();
    expect(find.text('每月自动计入收入'), findsNothing);
    expect(find.textContaining('10000'), findsNothing);

    // 5. 「资产」页点击「本月目标」与「核对总资产」：取消验证不打开弹窗，不泄露 3000 / 8000
    await tester.tap(find.text('资产'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('修改目标').first);
    await tester.tap(find.text('修改目标').first);
    await tester.pumpAndSettle();
    expect(find.text('设置本月存钱目标'), findsNothing);
    expect(find.textContaining('3000'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('edit-total-assets')));
    await tester.tap(find.byKey(const Key('edit-total-assets')));
    await tester.pumpAndSettle();
    expect(find.text('总资产金额'), findsNothing);
    expect(find.textContaining('8000'), findsNothing);
    expect(controller.amountsHidden, isTrue);
    expect(driver.calls, 6);

    // 6. 验证通过时放行「核对总资产」弹窗，但全局 amountsHidden 仍保持 true（背景不露白）
    driver.outcome = PrivacyAuthOutcome.authenticated;
    await tester.tap(find.byKey(const Key('edit-total-assets')));
    await tester.pumpAndSettle();
    expect(find.text('总资产金额'), findsOneWidget);
    expect(find.text('8000'), findsOneWidget);
    expect(controller.amountsHidden, isTrue);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¥'), findsNothing);
    expect(driver.calls, 7);
    expect(tester.takeException(), isNull);
  });
}
