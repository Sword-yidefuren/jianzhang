import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/state/voice_service.dart';
import 'package:jianzhang/ui/widgets/quick_entry.dart';

import 'voice_service_test.dart' show FakeVoiceEngine;

const capture = bool.fromEnvironment('JIANZHANG_CAPTURE');
const boundaryKey = Key('capture');
Future<void> shot(WidgetTester tester, String name) async {
  if (!capture) return;
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('.dev/redesign-$name.png');
    file.writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> setup(
  WidgetTester tester,
  LedgerController controller, {
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (capture) {
    await tester.runAsync(() async {
      for (final family in ['Segoe UI', 'Roboto', 'Ahem']) {
        final loader = FontLoader(family);
        loader.addFont(
          Future.value(
            ByteData.sublistView(
              File('C:/Windows/Fonts/NotoSansSC-VF.ttf').readAsBytesSync(),
            ),
          ),
        );
        await loader.load();
      }
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        Future.value(
          ByteData.sublistView(
            File(
              'C:/Users/Sword/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytesSync(),
          ),
        ),
      );
      await icons.load();
    });
  }
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: JianzhangApp(controller: controller),
    ),
  );
  if (scale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final mode in ['light', 'dark']) {
    testWidgets('390px $mode 四列分类、输入确认、保存均可用', (tester) async {
      final store = LedgerStore.inMemory();
      final controller = LedgerController(store)..setThemeMode(mode);
      await setup(tester, controller);
      await shot(tester, 'home-$mode');
      await tester.tap(find.byKey(const Key('add-entry')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('详细记'));
      await tester.pumpAndSettle();
      final food = tester.getRect(find.text('餐饮'));
      final home = tester.getRect(find.text('居住'));
      expect(food.top, closeTo(home.top, 1));
      expect(home.right, lessThanOrEqualTo(370));
      expect(find.text('其他'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shot(tester, 'categories-$mode');
      await tester.tap(find.text('餐饮'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确定金额'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('key-2')));
      await tester.tap(find.byKey(const ValueKey('key-5')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定金额'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存支出 ¥25'));
      await tester.pumpAndSettle();
      expect(controller.totalCount, 1);
      await tester.tap(find.byKey(const Key('add-entry')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('一句话'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('quick-entry-input')),
        '午饭二十五块，微信付的',
      );
      await tester.pumpAndSettle();
      await shot(tester, 'review-$mode');
      await tester.ensureVisible(find.byKey(const Key('quick-save')));
      await tester.tap(find.byKey(const Key('quick-save')));
      await tester.pumpAndSettle();
      expect(controller.totalCount, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('390px 1.5倍字号四页与三列目录不溢出', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory());
    await setup(tester, controller, scale: 1.5);
    for (final page in ['统计', '存钱', '设置', '记账']) {
      await tester.tap(find.text(page).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: page);
    }
    await tester.tap(find.byKey(const Key('add-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('详细记'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('居住')).dy,
      greaterThan(tester.getTopLeft(find.text('餐饮')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('390px 键盘弹出后仍能滚到保存按钮', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory());
    await setup(tester, controller);
    await tester.tap(find.byKey(const Key('add-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('quick-entry-input')),
      '午饭25微信',
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('quick-save')));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const Key('quick-save'))).dy,
      lessThanOrEqualTo(544),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('空输入框短按聚焦，长按后准备中松手不会开麦', (tester) async {
    final engine = FakeVoiceEngine()..initialization = Completer<bool>();
    final voice = VoiceService(engine: engine);
    final controller = LedgerController(LedgerStore.inMemory());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickEntry(controller: controller, voiceService: voice),
        ),
      ),
    );
    final field = find.byKey(const Key('quick-entry-input'));
    // The input is intentionally absorbed by the empty-field gesture surface.
    await tester.tapAt(tester.getCenter(field));
    await tester.pump();
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    final gesture = await tester.startGesture(tester.getCenter(field));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(voice.phase, VoicePhase.preparing);
    await gesture.up();
    await tester.pump();
    engine.initialization!.complete(true);
    await tester.pumpAndSettle();
    expect(engine.listened, 0);
    expect(voice.phase, VoicePhase.idle);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    voice.dispose();
  });

  testWidgets('语音结果待确认且保留原稿', (tester) async {
    final engine = FakeVoiceEngine();
    final voice = VoiceService(engine: engine);
    final controller = LedgerController(LedgerStore.inMemory());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: QuickEntry(controller: controller, voiceService: voice),
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('quick-entry-input')), '午饭');
    await tester.tap(find.byKey(const Key('voice-button')));
    await tester.pumpAndSettle();
    engine.result!('二十五块微信', true);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('quick-entry-input')))
          .controller!
          .text,
      '午饭 二十五块微信',
    );
    expect(controller.totalCount, 0);
    expect(find.text('保存支出 ¥25'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    voice.dispose();
  });
}
