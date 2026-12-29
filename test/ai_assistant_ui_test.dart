import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/ai_client.dart';
import 'package:jianzhang/domain/ai_config.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/pages/ai_settings_page.dart';
import 'package:jianzhang/ui/sheets/assistant_sheet.dart';
import 'package:jianzhang/ui/theme.dart';

class _StubTransport implements AiChatTransport {
  _StubTransport(this.handler);

  final Future<AiCompletionResponse> Function(
    AiAssistantConfig config,
    List<Map<String, dynamic>> messages,
    int callIdx,
  )
  handler;
  int calls = 0;

  @override
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  }) {
    final idx = calls++;
    return handler(config, messages, idx);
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

void main() {
  final now = DateTime(2026, 12, 29, 10, 30);

  testWidgets('未配置 AI 时空态展示快捷提示和配置入口', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showAssistantSheet(context, controller),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('本月消费复盘'), findsOneWidget);
    expect(find.byKey(const Key('assistant-setup-ai-btn')), findsOneWidget);
  });

  testWidgets('AI 多笔新增确认卡片支持取消勾选部分项并按确认落库', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    addTearDown(controller.dispose);
    controller.saveAiConfig(
      const AiAssistantConfig(
        enabled: true,
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        apiKey: 'sk-test-ui',
      ),
    );

    final transport = _StubTransport((_, _, idx) async {
      if (idx == 0) {
        return const AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'add_multi',
              name: 'propose_add_entries',
              argumentsJson:
                  '{"entries":[{"amount":26,"category":"餐饮","account":"微信","merchant":"牛肉面"},{"amount":18,"category":"餐饮","account":"微信","merchant":"美式咖啡"}]}',
            ),
          ],
        );
      }
      return const AiCompletionResponse(content: '已为你拆出 2 笔消费草稿。');
    });

    await tester.pumpWidget(
      _wrap(
        Builder(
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('assistant-input')),
      '午饭牛肉面26 咖啡18',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('assistant-send')));
    await tester.pumpAndSettle();

    expect(find.text('牛肉面'), findsOneWidget);
    expect(find.text('美式咖啡'), findsOneWidget);
    expect(controller.totalCount, 0);

    // 取消勾选第 2 笔（美式咖啡）
    final checkboxes = find.byType(Checkbox);
    expect(checkboxes, findsNWidgets(2));
    await tester.tap(checkboxes.last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('action-batch-confirm')));
    await tester.pumpAndSettle();

    expect(controller.totalCount, 1);
    expect(controller.store.allEntries().first.merchant, '牛肉面');
    expect(find.textContaining('已执行：新增 1 笔账目'), findsOneWidget);
  });

  testWidgets('AI 失败时展示报错并提供「改用本机规则查这句」无缝回退', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    addTearDown(controller.dispose);
    controller.addManual(
      occurredAt: DateTime(2026, 12, 20, 12),
      direction: EntryDirection.expense,
      amountCents: 3500,
      category: '餐饮',
      account: '微信',
      merchant: '沙县小吃',
    );
    controller.saveAiConfig(
      const AiAssistantConfig(
        enabled: true,
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        apiKey: 'sk-test-fail',
      ),
    );

    final transport = _StubTransport((_, _, _) async {
      throw const AiClientException(
        kind: AiErrorKind.network,
        message: '网络不可用或无法连接接口服务，可改用本机规则查询。',
      );
    });

    await tester.pumpWidget(
      _wrap(
        Builder(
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('assistant-input')),
      '本月餐饮花了多少',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('assistant-send')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-fallback-local-btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-fallback-local-btn')));
    await tester.pumpAndSettle();

    expect(find.textContaining('沙县小吃'), findsWidgets);
  });

  testWidgets('AiSettingsPage 支持切换预设、测试连接并保存开启', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    addTearDown(controller.dispose);

    final transport = _StubTransport((cfg, _, _) async {
      expect(cfg.providerId, 'gemini');
      return const AiCompletionResponse(content: 'OK');
    });

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AiSettingsPage(
                  controller: controller,
                  transport: transport,
                ),
              ),
            ),
            child: const Text('settings'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ai-enabled-switch')));
    await tester.tap(find.byKey(const Key('ai-preset-gemini')));
    await tester.enterText(
      find.byKey(const Key('ai-apikey-input')),
      'sk-gemini-demo',
    );
    await tester.pump();

    final testBtn = find.byKey(const Key('ai-test-btn'));
    await tester.scrollUntilVisible(
      testBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(testBtn);
    await tester.pumpAndSettle();

    expect(find.textContaining('连接成功'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('ai-save-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-save-btn')));
    await tester.pumpAndSettle();

    expect(controller.aiReady, isTrue);
    expect(controller.aiConfig.providerId, 'gemini');
    expect(controller.aiConfig.apiKey, 'sk-gemini-demo');
  });

  testWidgets('AI 修改与删除确认卡片展示变更差异，确认后才执行', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory(), now: now);
    addTearDown(controller.dispose);
    final coffeeId = controller.addManual(
      occurredAt: DateTime(2026, 12, 28, 9),
      direction: EntryDirection.expense,
      amountCents: 1800,
      category: '其他',
      account: '微信',
      merchant: '美式咖啡',
    );
    final dupId = controller.addManual(
      occurredAt: DateTime(2026, 12, 28, 12),
      direction: EntryDirection.expense,
      amountCents: 2800,
      category: '餐饮',
      account: '微信',
      merchant: '重复午饭',
    );
    controller.saveAiConfig(
      const AiAssistantConfig(
        enabled: true,
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        apiKey: 'sk-test-upd-del',
      ),
    );

    final transport = _StubTransport((_, _, idx) async {
      if (idx == 0) {
        return AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'u1',
              name: 'propose_update_entry',
              argumentsJson:
                  '{"entry_id":$coffeeId,"category":"餐饮","amount":22,"reason":"分类修正"}',
            ),
            AiToolCall(
              id: 'd1',
              name: 'propose_delete_entry',
              argumentsJson: '{"entry_id":$dupId,"reason":"记重了"}',
            ),
          ],
        );
      }
      return const AiCompletionResponse(content: '请核对以下修改和删除。');
    });

    await tester.pumpWidget(
      _wrap(
        Builder(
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
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('assistant-input')),
      '把咖啡改成餐饮22元，删掉重复午饭',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('assistant-send')));
    await tester.pumpAndSettle();

    expect(find.textContaining('分类：其他 → 餐饮'), findsOneWidget);
    expect(find.textContaining('金额：¥18 → ¥22'), findsOneWidget);
    expect(find.textContaining('删除「重复午饭」'), findsOneWidget);

    // 确认前不改库
    expect(controller.store.byId(coffeeId)!.category, '其他');
    expect(controller.store.byId(dupId), isNotNull);

    await tester.tap(find.byKey(const Key('action-batch-confirm')));
    await tester.pumpAndSettle();

    expect(controller.store.byId(coffeeId)!.category, '餐饮');
    expect(controller.store.byId(coffeeId)!.amountCents, 2200);
    expect(controller.store.byId(dupId), isNull);
    expect(find.textContaining('已执行：修改 1 笔账目，删除 1 笔账目'), findsOneWidget);
  });
}
