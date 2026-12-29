import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/ai_client.dart';
import 'package:jianzhang/domain/ai_config.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/sheets/assistant_sheet.dart';
import 'package:jianzhang/ui/theme.dart';
import 'package:jianzhang/ui/widgets/assistant_markdown.dart';

class _MdTransport implements AiChatTransport {
  const _MdTransport(this.reply);
  final String reply;

  @override
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  }) async {
    return AiCompletionResponse(content: reply);
  }
}

void main() {
  testWidgets('AssistantMarkdown 在 390px 窄屏渲染全部常用块级与行内语法无溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AppColors.apply(Brightness.light);

    const sample = '''
### 本月消费复盘
你本月总支出 **¥1,280**，归入 `餐饮` 的占比最高。

> 建议把非刚需消费控制在 **¥300** 以内。

- **餐饮**：¥560（*43%*）
- ~~已退款~~ 笔数不计入

1. 先留出固定房租
2. 再安排自由预算

| 分类 | 金额 | 占比 |
| --- | --- | --- |
| 餐饮 | ¥560 | 43% |
| 交通 | ¥180 | 14% |

---

```
budget = (assets * 0.6) * 0.05
```

详细说明见 [规则页](https://example.com)。
''';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.current(Brightness.light),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: AssistantMarkdown(data: sample),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('本月消费复盘'), findsOneWidget);
    expect(find.textContaining('¥1,280'), findsOneWidget);
    expect(find.textContaining('餐饮'), findsNWidgets(3));
    expect(find.byType(Table), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.textContaining('budget = (assets * 0.6) * 0.05'), findsOneWidget);
    expect(find.textContaining('###'), findsNothing);
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets('未闭合 Markdown 标记安全降级不抛异常', (tester) async {
    AppColors.apply(Brightness.dark);
    const broken = '**未闭合加粗 `未闭合代码 [未闭合链接(abc\n```\n没有结束围栏';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.current(Brightness.dark),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: AssistantMarkdown(data: broken),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('未闭合加粗'), findsOneWidget);
  });

  testWidgets('AssistantSheet 对 AI 回复执行 Markdown 渲染且无原始标记', (tester) async {
    final controller = LedgerController(LedgerStore.inMemory());
    addTearDown(controller.dispose);
    controller.saveAiConfig(
      const AiAssistantConfig(
        enabled: true,
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-flash',
        apiKey: 'sk-md-test',
      ),
    );

    const transport = _MdTransport('### 消费总结\n- **餐饮**：¥46');
    await tester.pumpWidget(
      MaterialApp(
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
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('assistant-input')), '总结一下');
    await tester.tap(find.byKey(const Key('assistant-send')));
    await tester.pumpAndSettle();

    expect(find.byType(AssistantMarkdown), findsOneWidget);
    expect(find.text('消费总结'), findsOneWidget);
    expect(find.textContaining('###'), findsNothing);
    expect(find.textContaining('**'), findsNothing);
  });
}
