import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/app.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/ai_client.dart';
import 'package:jianzhang/domain/ai_config.dart';
import 'package:jianzhang/domain/assistant_history_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/pages/theme_picker_page.dart';
import 'package:jianzhang/ui/sheets/assistant_sheet.dart';
import 'package:jianzhang/ui/theme.dart';
import 'package:jianzhang/ui/widgets/crane_fab.dart';
import 'package:path/path.dart' as p;

class _HistoryStubTransport implements AiChatTransport {
  _HistoryStubTransport(this.handler);

  final Future<AiCompletionResponse> Function(
    List<Map<String, dynamic>> messages,
    int callIdx,
  )
  handler;
  final List<List<Map<String, dynamic>>> recordedMessages = [];

  @override
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  }) {
    final snapshot = messages.map((m) => Map<String, dynamic>.from(m)).toList();
    recordedMessages.add(snapshot);
    return handler(snapshot, recordedMessages.length - 1);
  }
}

void main() {
  final now = DateTime(2026, 12, 29, 13, 30);

  group('多主题配色与自由取色', () {
    test('全部预设浅深色盘互不相同，自由取色可推导和谐色盘', () {
      final lightPapers = <int>{};
      final darkPapers = <int>{};
      for (final preset in appThemePresets) {
        final light = AppPalette.resolve(Brightness.light, themeId: preset.id);
        final dark = AppPalette.resolve(Brightness.dark, themeId: preset.id);
        expect(light.isDark, isFalse);
        expect(dark.isDark, isTrue);
        expect(light.paper, isNot(dark.paper));
        lightPapers.add(light.paper.toARGB32());
        darkPapers.add(dark.paper.toARGB32());
      }
      expect(lightPapers.length, appThemePresets.length);
      expect(darkPapers.length, appThemePresets.length);

      final customLight = AppPalette.fromSeed(
        Brightness.light,
        const Color(0xFF3E6B89),
      );
      final customDark = AppPalette.fromSeed(
        Brightness.dark,
        const Color(0xFF3E6B89),
      );
      expect(customLight.paper, isNot(customDark.paper));
      expect(customLight.accent, isNot(customLight.paper));
      expect(customDark.accent, isNot(customDark.paper));
    });

    test('setThemeColor 持久化到 SQLite settings 并在重启后恢复', () {
      final tempDir = Directory.systemTemp.createTempSync('jz_theme_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final dbPath = p.join(tempDir.path, 'ledger.sqlite');

      final c1 = LedgerController(LedgerStore.open(dbPath), now: now);
      c1.setThemeColor('custom', customSeed: 0xFFB35C37);
      c1.dispose();

      final c2 = LedgerController(LedgerStore.open(dbPath), now: now);
      expect(c2.themeColorId, 'custom');
      expect(c2.customThemeSeed, 0xFFB35C37);
      c2.dispose();
    });

    testWidgets('ThemePickerPage 实时切换预设主题与自定义配色', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now)
        ..setThemeMode('light');
      addTearDown(controller.dispose);

      await tester.pumpWidget(JianzhangApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('主题配色'));
      await tester.pumpAndSettle();

      expect(find.byType(ThemePickerPage), findsOneWidget);
      final initialPaper = AppColors.paper;

      await tester.tap(find.byKey(const Key('theme-preset-pine')));
      await tester.pumpAndSettle();
      expect(controller.themeColorId, 'pine');
      expect(AppColors.paper, isNot(initialPaper));

      final pineAccent = AppColors.accent;
      final catIcon = find.byKey(const Key('assistant-icon-cat_gemini'));
      await tester.scrollUntilVisible(
        catIcon,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(catIcon);
      await tester.pumpAndSettle();
      expect(controller.assistantIconId, 'cat_gemini');

      final orbitIcon = find.byKey(const Key('assistant-icon-gemini_orbit'));
      await tester.ensureVisible(orbitIcon);
      await tester.pumpAndSettle();
      await tester.tap(orbitIcon);
      await tester.pumpAndSettle();
      expect(controller.assistantIconId, 'gemini_orbit');

      final swatch = find.byKey(const Key('custom-swatch-1'));
      await tester.scrollUntilVisible(
        swatch,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(swatch);
      await tester.pumpAndSettle();
      expect(controller.themeColorId, 'custom');
      expect(controller.customThemeSeed, 0xFFB35C37);
      expect(AppColors.accent, isNot(pineAccent));

      final beforeHueAccent = AppColors.accent;
      final slider = find.byKey(const Key('custom-hue-slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(controller.themeColorId, 'custom');
      expect(AppColors.accent, isNot(beforeHueAccent));
    });
  });

  group('小助手历史聊天持久化', () {
    test('磁盘存储支持读取、60条上限裁剪，且不包含在 .sqlite 备份中', () {
      final tempDir = Directory.systemTemp.createTempSync('jz_history_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final dbPath = p.join(tempDir.path, 'ledger.sqlite');
      final bakPath = p.join(tempDir.path, 'backup.sqlite');
      final store = LedgerStore.open(dbPath);
      final historyStore = AssistantHistoryStore.forDatabasePath(dbPath);

      final items = [
        for (var i = 1; i <= 75; i++)
          StoredAssistantMessage(
            isUser: i.isOdd,
            text: '唯一聊天标记_$i',
            isAiTurn: true,
          ),
      ];
      historyStore.save(items);

      final loaded = AssistantHistoryStore.forDatabasePath(dbPath).load();
      expect(loaded.length, AssistantHistoryStore.maxMessages);
      expect(loaded.first.text, '唯一聊天标记_16');
      expect(loaded.last.text, '唯一聊天标记_75');

      store.backupTo(bakPath);
      final backupText = latin1.decode(
        File(bakPath).readAsBytesSync(),
        allowInvalid: true,
      );
      expect(backupText, isNot(contains('唯一聊天标记_75')));

      historyStore.clear();
      expect(AssistantHistoryStore.forDatabasePath(dbPath).load(), isEmpty);
      store.close();
    });

    testWidgets('关闭重开小助手保留历史与引用账目、续接多轮上下文，清空后重置，隐藏态不可见', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      final lunchId = controller.addManual(
        occurredAt: DateTime(2026, 12, 28, 12),
        direction: EntryDirection.expense,
        amountCents: 2800,
        category: '餐饮',
        account: '微信',
        merchant: '猪脚饭',
      );
      controller.saveAiConfig(
        const AiAssistantConfig(
          enabled: true,
          providerId: 'deepseek',
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-flash',
          apiKey: 'sk-history-test',
        ),
      );

      final transport = _HistoryStubTransport((messages, idx) async {
        if (idx == 0) {
          return const AiCompletionResponse(
            content: '',
            toolCalls: [
              AiToolCall(
                id: 'q1',
                name: 'query_entries',
                argumentsJson: '{"category":"餐饮"}',
              ),
            ],
          );
        }
        if (idx == 1) {
          return const AiCompletionResponse(content: '你最近吃了猪脚饭 28 元。');
        }
        // 重开后第 2 轮提问，messages 必须带回上一轮历史
        expect(
          messages.any(
            (m) => m['role'] == 'user' && m['content'] == '我最近吃了什么',
          ),
          isTrue,
        );
        expect(
          messages.any(
            (m) =>
                m['role'] == 'assistant' &&
                m['content'] == '你最近吃了猪脚饭 28 元。',
          ),
          isTrue,
        );
        return const AiCompletionResponse(content: '就是那笔猪脚饭。');
      });

      Widget host() => MaterialApp(
        theme: AppTheme.current(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showAssistantSheet(
                context,
                controller,
                aiTransport: transport,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.pumpWidget(host());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('assistant-input')),
        '我最近吃了什么',
      );
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();
      expect(find.text('你最近吃了猪脚饭 28 元。'), findsOneWidget);
      expect(find.text('猪脚饭'), findsOneWidget);
      expect(controller.store.byId(lunchId), isNotNull);

      // 关闭弹窗并重开，验证历史消息与真实账目卡片仍在
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('我最近吃了什么'), findsOneWidget);
      expect(find.text('你最近吃了猪脚饭 28 元。'), findsOneWidget);
      expect(find.text('猪脚饭'), findsOneWidget);

      // 开启隐藏金额后历史消息完全不可见
      controller.setAmountsHidden(true);
      await tester.pumpAndSettle();
      expect(find.text('金额已隐藏'), findsOneWidget);
      expect(find.text('你最近吃了猪脚饭 28 元。'), findsNothing);
      controller.setAmountsHidden(false);
      await tester.pumpAndSettle();

      // 续聊携带历史上下文
      await tester.enterText(
        find.byKey(const Key('assistant-input')),
        '哪一笔来着',
      );
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();
      expect(find.text('就是那笔猪脚饭。'), findsOneWidget);

      // 清空对话后重开为空态
      await tester.tap(find.byTooltip('清空对话'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('你最近吃了猪脚饭 28 元。'), findsNothing);
      expect(find.text('本月消费复盘'), findsOneWidget);
    });
  });

  group('小助手 11 款可切换图标', () {
    test('默认图标为 gemini_duo 并可持久化切换', () {
      final tempDir = Directory.systemTemp.createTempSync('jz_icon_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final dbPath = p.join(tempDir.path, 'ledger.sqlite');

      final c1 = LedgerController(LedgerStore.open(dbPath), now: now);
      expect(c1.assistantIconId, 'gemini_duo');
      c1.setAssistantIcon('cat_gemini');
      c1.dispose();

      final c2 = LedgerController(LedgerStore.open(dbPath), now: now);
      expect(c2.assistantIconId, 'cat_gemini');
      c2.dispose();
    });

    testWidgets('全部 11 款图标均可正常绘制无异常', (tester) async {
      AppColors.apply(Brightness.light);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in assistantIconPresets)
                  AssistantMark(
                    color: AppColors.accent,
                    size: 24,
                    iconId: item.id,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(assistantIconPresets.length, 11);
    });
  });
}
