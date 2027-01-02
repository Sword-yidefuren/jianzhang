import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/ai_assistant_engine.dart';
import 'package:jianzhang/domain/ai_client.dart';
import 'package:jianzhang/domain/ai_config.dart';
import 'package:jianzhang/domain/assistant_history_store.dart';
import 'package:jianzhang/domain/assistant_suggestions.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:jianzhang/ui/sheets/assistant_sheet.dart';
import 'package:jianzhang/ui/theme.dart';

class _DirectHttpOverrides extends HttpOverrides {}

class _FakeStreamingTransport implements AiStreamingChatTransport {
  _FakeStreamingTransport({required this.streamHandler});

  final Future<AiCompletionResponse> Function(
    AiAssistantConfig config,
    List<Map<String, dynamic>> messages,
    int callIdx, {
    AiCancelToken? cancelToken,
    void Function(String delta)? onContent,
    void Function(String delta)? onReasoning,
  })
  streamHandler;

  int calls = 0;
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
    return streamChatCompletion(
      config: config,
      messages: messages,
      tools: tools,
      modelOverride: modelOverride,
      timeout: timeout,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<AiCompletionResponse> streamChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    Duration idleTimeout = const Duration(seconds: 60),
    AiCancelToken? cancelToken,
    void Function(String contentDelta)? onContent,
    void Function(String reasoningDelta)? onReasoning,
  }) {
    final idx = calls++;
    recordedMessages.add(
      messages.map((m) => Map<String, dynamic>.from(m)).toList(),
    );
    return streamHandler(
      config,
      messages,
      idx,
      cancelToken: cancelToken,
      onContent: onContent,
      onReasoning: onReasoning,
    );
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

AiAssistantConfig _testConfig() => const AiAssistantConfig(
  enabled: true,
  providerId: 'deepseek',
  baseUrl: 'https://api.deepseek.com/v1',
  model: 'deepseek-flash',
  apiKey: 'sk-stream-test',
);

void main() {
  final now = DateTime(2026, 12, 15, 10, 30);

  group('AiSseAccumulator', () {
    test('拼接多片 content、reasoning、tool_calls 并忽略坏 JSON 与注释', () {
      final contents = <String>[];
      final reasonings = <String>[];
      final acc = AiSseAccumulator(
        onContent: contents.add,
        onReasoning: reasonings.add,
      );

      final lines = [
        '',
        ': keep-alive',
        'data: {not-valid-json',
        'data: {"choices":[{"delta":{"reasoning_content":"先查"}}]}',
        'data: {"choices":[{"delta":{"reasoning_content":"一下账本"}}]}',
        'data: {"choices":[{"delta":{"content":"本月"}}]}',
        'data: {"choices":[{"delta":{"content":"支出 100 元"}}]}',
        'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_abc","function":{"name":"get_period_stats","arguments":"{\\"mo"}}]}}]}',
        'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"nth\\":\\"2026-"}}]}}]}',
        'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"12\\"}"}}]}}]}',
        'data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}',
        'data: [DONE]',
        'data: {"choices":[{"delta":{"content":"不应被读取"}}]}',
      ];

      for (final line in lines) {
        acc.addLine(line);
        if (acc.done) break;
      }

      expect(acc.done, isTrue);
      expect(contents, ['本月', '支出 100 元']);
      expect(reasonings, ['先查', '一下账本']);

      final resp = acc.build();
      expect(resp.content, '本月支出 100 元');
      expect(resp.reasoningContent, '先查一下账本');
      expect(resp.finishReason, 'tool_calls');
      expect(resp.toolCalls, hasLength(1));
      expect(resp.toolCalls.first.id, 'call_abc');
      expect(resp.toolCalls.first.name, 'get_period_stats');
      expect(resp.toolCalls.first.argumentsJson, '{"month":"2026-12"}');
    });
  });

  group('assistant_suggestions', () {
    test('extractFollowUps 解析追问并去重限流', () {
      const raw = '本月支出 3280 元，餐饮占比最高。\n〔追问〕 1. 和上月比呢？｜「餐饮花在哪」｜和上月比呢？｜怎么省一点｜超过二十个字符的追问建议应该会被自动过滤掉呀呀呀｜第四条';
      final parsed = extractFollowUps(raw);
      expect(parsed.body, '本月支出 3280 元，餐饮占比最高。');
      expect(parsed.followUps, ['和上月比呢？', '餐饮花在哪', '怎么省一点']);

      final plain = extractFollowUps('普通回复没有标记');
      expect(plain.body, '普通回复没有标记');
      expect(plain.followUps, isEmpty);
    });

    test('stripFollowUpForDisplay 裁剪完整与未完结标记前缀', () {
      expect(stripFollowUpForDisplay('你好〔'), '你好');
      expect(stripFollowUpForDisplay('你好〔追'), '你好');
      expect(stripFollowUpForDisplay('你好〔追问'), '你好');
      expect(stripFollowUpForDisplay('你好\n〔追问〕和上月比'), '你好');
      expect(stripFollowUpForDisplay('正常内容'), '正常内容');
    });

    test('buildStarterPrompts 随月初/月中/月底切换', () {
      final early = buildStarterPrompts(DateTime(2026, 12, 3));
      expect(early.first, '上月消费复盘');
      expect(early[1], '买 300 元东西超非刚需吗');

      final mid = buildStarterPrompts(DateTime(2026, 12, 15));
      expect(mid.first, '本月消费复盘');
      expect(mid[1], '买 300 元东西超非刚需吗');

      final late = buildStarterPrompts(DateTime(2026, 12, 28));
      expect(late.first, '本月消费复盘');
      expect(late[1], '这个月能存多少');
    });
  });

  group('AiAssistantEngine 流式与取消', () {
    test('流式工具调用回传 reasoning_content，并剥离流中追问标记', () async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.addManual(
        amountCents: 3500,
        direction: EntryDirection.expense,
        category: '餐饮',
        account: '微信',
        merchant: '拉面馆',
        occurredAt: DateTime(2026, 12, 12, 12),
      );
      controller.saveAiConfig(_testConfig());

      final updates = <AiStreamUpdate>[];
      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          if (idx == 0) {
            onReasoning?.call('需要查 12 月');
            onReasoning?.call('统计数据');
            return const AiCompletionResponse(
              content: '',
              reasoningContent: '需要查 12 月统计数据',
              toolCalls: [
                AiToolCall(
                  id: 'tc_stats',
                  name: 'get_period_stats',
                  argumentsJson: '{"month":"2026-12"}',
                ),
              ],
            );
          }
          onContent?.call('12月共支出');
          onContent?.call(' 35 元。');
          onContent?.call('\n〔追');
          onContent?.call('问〕和上月比呢？｜餐饮花在哪');
          return const AiCompletionResponse(
            content: '12月共支出 35 元。\n〔追问〕和上月比呢？｜餐饮花在哪',
          );
        },
      );

      final result = await AiAssistantEngine.ask(
        controller: controller,
        rawQuery: '本月花了多少',
        transport: transport,
        onStream: updates.add,
        now: now,
      );

      expect(result.error, isNull);
      expect(result.text, '12月共支出 35 元。');
      expect(result.text, isNot(contains('〔追问〕')));
      expect(result.followUps, ['和上月比呢？', '餐饮花在哪']);
      expect(result.reasoning, '需要查 12 月统计数据');

      final contentSnapshots = updates
          .map((u) => u.content)
          .where((c) => c.isNotEmpty)
          .toList();
      expect(contentSnapshots.length, greaterThanOrEqualTo(2));
      for (final snap in contentSnapshots) {
        expect(snap, isNot(contains('〔追')));
        expect(snap, isNot(contains('〔追问〕')));
      }
      expect(
        contentSnapshots.last.length,
        greaterThan(contentSnapshots.first.length),
      );

      final round2Messages = transport.recordedMessages[1];
      final assistantTurn = round2Messages.firstWhere(
        (m) => m['role'] == 'assistant',
      );
      expect(assistantTurn['reasoning_content'], '需要查 12 月统计数据');
    });

    test('流式取消保留已生成内容并标记 stopped', () async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());

      final token = AiCancelToken();
      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          onContent?.call('已经生成的前半段分析');
          cancelToken?.cancel();
          throw const AiClientException(
            kind: AiErrorKind.cancelled,
            message: '已取消本次请求。',
          );
        },
      );

      final result = await AiAssistantEngine.ask(
        controller: controller,
        rawQuery: '做个详细分析',
        transport: transport,
        cancelToken: token,
        onStream: (_) {},
        now: now,
      );

      expect(result.stopped, isTrue);
      expect(result.error, isNull);
      expect(result.text, contains('已经生成的前半段分析'));
      expect(result.text, contains('已停止生成'));
    });

    test('隐藏金额下传入 onStream 仍硬阻断（0 次网络调用）', () async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());
      controller.setAmountsHidden(true);

      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async => const AiCompletionResponse(content: '不应被调用'),
      );

      final result = await AiAssistantEngine.ask(
        controller: controller,
        rawQuery: '本月花了多少',
        transport: transport,
        onStream: (_) {},
        now: now,
      );

      expect(result.lockedBlocked, isTrue);
      expect(transport.calls, 0);
    });
  });

  group('StoredAssistantMessage followUps 序列化', () {
    test('支持往返序列化并兼容旧版无 followUps 的 JSON', () {
      const msg = StoredAssistantMessage(
        isUser: false,
        text: '本月花了 200',
        scopeLabel: 'DeepSeek',
        isAiTurn: true,
        followUps: ['和上月比呢？', '餐饮占比'],
      );
      final jsonMap = msg.toJson();
      expect(jsonMap['followUps'], ['和上月比呢？', '餐饮占比']);
      final restored = StoredAssistantMessage.fromJson(jsonMap);
      expect(restored, isNotNull);
      expect(restored!.followUps, ['和上月比呢？', '餐饮占比']);

      final legacy = StoredAssistantMessage.fromJson({
        'isUser': false,
        'text': '旧版消息',
        'scopeLabel': 'DeepSeek',
        'isAiTurn': true,
      });
      expect(legacy, isNotNull);
      expect(legacy!.followUps, isEmpty);
    });
  });

  group('AssistantSheet 流式、长按菜单与追问交互', () {
    testWidgets('流式过程展示部分文字，完成后展示追问标签且点击触发新请求', (
      tester,
    ) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());

      final gate = Completer<void>();
      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          if (idx == 0) {
            onReasoning?.call('先看总体开销');
            onContent?.call('正在生成的半句');
            await gate.future;
            onContent?.call('完整内容。\n〔追问〕看餐饮明细｜对比上月');
            return const AiCompletionResponse(
              content: '正在生成的半句完整内容。\n〔追问〕看餐饮明细｜对比上月',
              reasoningContent: '先看总体开销',
            );
          }
          onContent?.call('已为你查到餐饮明细。');
          return const AiCompletionResponse(content: '已为你查到餐饮明细。');
        },
      );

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

      await tester.enterText(find.byKey(const Key('assistant-input')), '分析本月');
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pump();

      expect(find.textContaining('正在生成的半句'), findsOneWidget);
      expect(find.byKey(const Key('assistant-stop-btn')), findsOneWidget);
      expect(find.byKey(const Key('assistant-reasoning-toggle')), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.textContaining('正在生成的半句完整内容。'), findsOneWidget);
      expect(find.byKey(const Key('assistant-followup-0')), findsOneWidget);
      expect(find.byKey(const Key('assistant-followup-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('assistant-followup-0')));
      await tester.pumpAndSettle();
      expect(transport.calls, 2);
      expect(find.text('已为你查到餐饮明细。'), findsOneWidget);
    });

    testWidgets('长按 AI 气泡可复制（不含追问标记）与重新生成，长按用户气泡可编辑重发', (
      tester,
    ) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());

      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              copiedText = args?['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          if (idx == 0) {
            return const AiCompletionResponse(
              content: '第一版回答。\n〔追问〕继续看看',
            );
          }
          return const AiCompletionResponse(content: '第二版回答。');
        },
      );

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

      await tester.enterText(find.byKey(const Key('assistant-input')), '初始问题');
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();

      // 复制 AI 气泡
      await tester.longPress(find.text('第一版回答。'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('msg-action-copy')));
      await tester.pumpAndSettle();
      expect(copiedText, '第一版回答。');

      // 重新生成
      await tester.longPress(find.text('第一版回答。'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('msg-action-regenerate')));
      await tester.pumpAndSettle();
      expect(transport.calls, 2);
      expect(find.text('第一版回答。'), findsNothing);
      expect(find.text('第二版回答。'), findsOneWidget);

      // 编辑重发最后一条用户消息
      await tester.longPress(find.text('初始问题'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('msg-action-edit')));
      await tester.pumpAndSettle();

      final input = tester.widget<TextField>(
        find.byKey(const Key('assistant-input')),
      );
      expect(input.controller!.text, '初始问题');
      expect(find.text('第二版回答。'), findsNothing);
    });

    testWidgets('思考过程面板默认收起，点击可展开与再次收起', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());

      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          onReasoning?.call('第一步核对12月支出明细');
          onContent?.call('结论在这里。');
          return const AiCompletionResponse(
            content: '结论在这里。',
            reasoningContent: '第一步核对12月支出明细',
          );
        },
      );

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

      await tester.enterText(find.byKey(const Key('assistant-input')), '帮我看看');
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pumpAndSettle();

      // 默认收起：能看到切换条，但看不到思考正文
      expect(find.byKey(const Key('assistant-reasoning-toggle')), findsOneWidget);
      expect(find.text('第一步核对12月支出明细'), findsNothing);

      // 点击展开
      await tester.tap(find.byKey(const Key('assistant-reasoning-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('第一步核对12月支出明细'), findsOneWidget);

      // 再次点击收起
      await tester.tap(find.byKey(const Key('assistant-reasoning-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('第一步核对12月支出明细'), findsNothing);
    });

    testWidgets('流式生成中途点击「停止」保留已输出内容并隐藏停止条', (tester) async {
      final controller = LedgerController(LedgerStore.inMemory(), now: now);
      addTearDown(controller.dispose);
      controller.saveAiConfig(_testConfig());

      final transport = _FakeStreamingTransport(
        streamHandler: (
          config,
          messages,
          idx, {
          cancelToken,
          onContent,
          onReasoning,
        }) async {
          final cancelled = Completer<void>();
          cancelToken?.onCancel(() {
            if (!cancelled.isCompleted) cancelled.complete();
          });
          onContent?.call('已经输出的部分结论');
          await cancelled.future;
          throw const AiClientException(
            kind: AiErrorKind.cancelled,
            message: '已取消本次请求。',
          );
        },
      );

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

      await tester.enterText(find.byKey(const Key('assistant-input')), '详细复盘');
      await tester.tap(find.byKey(const Key('assistant-send')));
      await tester.pump();

      expect(find.textContaining('已经输出的部分结论'), findsOneWidget);
      expect(find.byKey(const Key('assistant-stop-btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('assistant-stop-btn')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('assistant-stop-btn')), findsNothing);
      expect(find.textContaining('已经输出的部分结论'), findsOneWidget);
      expect(find.textContaining('已停止生成'), findsOneWidget);
    });
  });

  group('HttpAiChatTransport 真实 HTTP SSE 端到端', () {
    Future<void> runWithRealHttp(Future<void> Function() body) {
      return HttpOverrides.runWithHttpOverrides(body, _DirectHttpOverrides());
    }

    AiAssistantConfig localConfig(int port) => AiAssistantConfig(
      enabled: true,
      providerId: 'custom',
      baseUrl: 'http://127.0.0.1:$port/v1',
      model: 'mock-model',
      apiKey: 'sk-local',
    );

    test('分片 SSE（含拆分 UTF-8 中文、reasoning、tool_calls、[DONE]）', () async {
      await runWithRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((req) async {
          expect(req.uri.path, '/v1/chat/completions');
          final bodyText = await utf8.decoder.bind(req).join();
          final payload = jsonDecode(bodyText) as Map<String, dynamic>;
          expect(payload['stream'], isTrue);

          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.bufferOutput = false;

          final chunk1 = utf8.encode(
            'data: {"choices":[{"delta":{"reasoning_content":"先查"}}]}\n\n',
          );
          req.response.add(chunk1);
          await req.response.flush();

          // 把多字节中文字符「账」拆在两个 TCP 分片之间发送
          final splitBytes = utf8.encode(
            'data: {"choices":[{"delta":{"content":"本月账"}}]}\n\n',
          );
          final zhangBytes = utf8.encode('账');
          final idxZhang = _indexOfSublist(splitBytes, zhangBytes);
          expect(idxZhang, greaterThan(0));
          req.response.add(splitBytes.sublist(0, idxZhang + 2));
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 10));
          req.response.add(splitBytes.sublist(idxZhang + 2));
          await req.response.flush();

          req.response.add(
            utf8.encode(
              'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c1","function":{"name":"get_period_stats","arguments":"{\\"month\\":"}}]}}]}\n\n'
              'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\\"2026-12\\"}"}}]}}]}\n\n'
              'data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}\n\n'
              'data: [DONE]\n\n',
            ),
          );
          await req.response.close();
        });

        final contentDeltas = <String>[];
        final reasoningDeltas = <String>[];
        const transport = HttpAiChatTransport();
        final resp = await transport.streamChatCompletion(
          config: localConfig(server.port),
          messages: const [
            {'role': 'user', 'content': '查账'},
          ],
          onContent: contentDeltas.add,
          onReasoning: reasoningDeltas.add,
        );

        expect(reasoningDeltas, ['先查']);
        expect(contentDeltas.join(), '本月账');
        expect(resp.content, '本月账');
        expect(resp.reasoningContent, '先查');
        expect(resp.finishReason, 'tool_calls');
        expect(resp.toolCalls, hasLength(1));
        expect(resp.toolCalls.first.id, 'c1');
        expect(resp.toolCalls.first.name, 'get_period_stats');
        expect(resp.toolCalls.first.argumentsJson, '{"month":"2026-12"}');
      });
    });

    test('服务端忽略 stream 返回 JSON 时自动回退解析并回调 onContent', () async {
      await runWithRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((req) async {
          await utf8.decoder.bind(req).join();
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {
                    'content': '非流式回退结果',
                    'reasoning_content': '思考内容',
                  },
                },
              ],
            }),
          );
          await req.response.close();
        });

        final contentDeltas = <String>[];
        final reasoningDeltas = <String>[];
        const transport = HttpAiChatTransport();
        final resp = await transport.streamChatCompletion(
          config: localConfig(server.port),
          messages: const [
            {'role': 'user', 'content': '你好'},
          ],
          onContent: contentDeltas.add,
          onReasoning: reasoningDeltas.add,
        );

        expect(resp.content, '非流式回退结果');
        expect(resp.reasoningContent, '思考内容');
        expect(contentDeltas, ['非流式回退结果']);
        expect(reasoningDeltas, ['思考内容']);
      });
    });

    test('真实 SSE 中途取消快速抛出 cancelled 且不悬挂', () async {
      await runWithRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final releaseServer = Completer<void>();
        addTearDown(() async {
          if (!releaseServer.isCompleted) releaseServer.complete();
          await server.close(force: true);
        });

        server.listen((req) async {
          await utf8.decoder.bind(req).join();
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.bufferOutput = false;
          try {
            req.response.add(
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"前半段"}}]}\n\n',
              ),
            );
            await req.response.flush();
            await releaseServer.future;
            await req.response.close();
          } catch (_) {}
        });

        final token = AiCancelToken();
        final gotFirst = Completer<void>();
        const transport = HttpAiChatTransport();

        final future = transport.streamChatCompletion(
          config: localConfig(server.port),
          messages: const [
            {'role': 'user', 'content': '长输出'},
          ],
          cancelToken: token,
          onContent: (_) {
            if (!gotFirst.isCompleted) gotFirst.complete();
          },
        );

        await gotFirst.future;
        token.cancel();

        await expectLater(
          future.timeout(const Duration(seconds: 3)),
          throwsA(
            isA<AiClientException>().having(
              (e) => e.kind,
              'kind',
              AiErrorKind.cancelled,
            ),
          ),
        );
      });
    });

    test('真实 SSE 空闲超时抛出 timeout', () async {
      await runWithRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final releaseServer = Completer<void>();
        addTearDown(() async {
          if (!releaseServer.isCompleted) releaseServer.complete();
          await server.close(force: true);
        });

        server.listen((req) async {
          await utf8.decoder.bind(req).join();
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.bufferOutput = false;
          try {
            req.response.add(
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"开头"}}]}\n\n',
              ),
            );
            await req.response.flush();
            await releaseServer.future;
            await req.response.close();
          } catch (_) {}
        });

        const transport = HttpAiChatTransport();
        await expectLater(
          transport.streamChatCompletion(
            config: localConfig(server.port),
            messages: const [
              {'role': 'user', 'content': '慢响应'},
            ],
            idleTimeout: const Duration(milliseconds: 120),
          ),
          throwsA(
            isA<AiClientException>().having(
              (e) => e.kind,
              'kind',
              AiErrorKind.timeout,
            ),
          ),
        );
      });
    });

    test('真实 HTTP 401 映射为 authFailed', () async {
      await runWithRealHttp(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((req) async {
          await utf8.decoder.bind(req).join();
          req.response.statusCode = 401;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'error': {'message': 'Invalid API key'},
            }),
          );
          await req.response.close();
        });

        const transport = HttpAiChatTransport();
        await expectLater(
          transport.streamChatCompletion(
            config: localConfig(server.port),
            messages: const [
              {'role': 'user', 'content': '测试'},
            ],
          ),
          throwsA(
            isA<AiClientException>().having(
              (e) => e.kind,
              'kind',
              AiErrorKind.authFailed,
            ),
          ),
        );
      });
    });
  });
}

int _indexOfSublist(List<int> haystack, List<int> needle) {
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}
