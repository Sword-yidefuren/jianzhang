import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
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
}
