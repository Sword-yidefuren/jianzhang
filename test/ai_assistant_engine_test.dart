import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/data/recurring_bill.dart';
import 'package:jianzhang/domain/ai_assistant_engine.dart';
import 'package:jianzhang/domain/ai_client.dart';
import 'package:jianzhang/domain/ai_config.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/state/ledger_controller.dart';
import 'package:path/path.dart' as p;

class _RecordedRequest {
  _RecordedRequest({
    required this.config,
    required this.messages,
    required this.tools,
    required this.modelOverride,
  });

  final AiAssistantConfig config;
  final List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>>? tools;
  final String? modelOverride;
}

class _FakeTransport implements AiChatTransport {
  _FakeTransport(this.handler);

  final Future<AiCompletionResponse> Function(_RecordedRequest req, int callIdx)
  handler;
  final List<_RecordedRequest> requests = [];

  @override
  Future<AiCompletionResponse> createChatCompletion({
    required AiAssistantConfig config,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    String? modelOverride,
    Duration timeout = const Duration(seconds: 45),
    AiCancelToken? cancelToken,
  }) async {
    final req = _RecordedRequest(
      config: config,
      messages: messages.map((m) => Map<String, dynamic>.from(m)).toList(),
      tools: tools,
      modelOverride: modelOverride,
    );
    requests.add(req);
    return handler(req, requests.length - 1);
  }
}

LedgerController _seed({DateTime? now}) {
  final base = now ?? DateTime(2026, 12, 29, 10, 30);
  final store = LedgerStore.inMemory();
  final controller = LedgerController(store, now: base);
  controller.setTotalAssets(1000000, asOf: base);
  controller.addManual(
    occurredAt: DateTime(2026, 12, 28, 12),
    direction: EntryDirection.expense,
    amountCents: 2800,
    category: '餐饮',
    account: '微信',
    merchant: '黄焖鸡米饭',
    note: '私密午饭备注',
  );
  controller.addManual(
    occurredAt: DateTime(2026, 12, 27, 9),
    direction: EntryDirection.expense,
    amountCents: 1800,
    category: '餐饮',
    account: '支付宝',
    merchant: '瑞幸咖啡',
    note: '拿铁',
  );
  controller.addManual(
    occurredAt: DateTime(2026, 12, 1, 9),
    direction: EntryDirection.income,
    amountCents: 800000,
    category: '工资',
    account: '银行卡',
    merchant: '公司发薪',
  );
  controller.addRecurringRule(
    RecurringRule(
      title: '房租',
      amountCents: 250000,
      category: '居住',
      account: '银行卡',
      frequency: RecurringFrequency.monthly,
      dayOfMonth: 30,
      startDate: DateTime(2026, 12, 1),
      createdAt: base,
      updatedAt: base,
    ),
  );
  controller.saveAiConfig(
    const AiAssistantConfig(
      enabled: true,
      providerId: 'deepseek',
      baseUrl: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
      visionModel: 'deepseek-vl-test',
      apiKey: 'sk-test-key-12345',
    ),
  );
  return controller;
}

void main() {
  final now = DateTime(2026, 12, 29, 10, 30);

  test('隐藏金额模式硬阻断 AI 请求（0 次网络调用）', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);
    controller.setAmountsHidden(true);

    final transport = _FakeTransport(
      (_, _) async => const AiCompletionResponse(content: '不应被调用'),
    );
    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '本月花了多少',
      transport: transport,
      now: now,
    );

    expect(result.lockedBlocked, isTrue);
    expect(transport.requests, isEmpty);
  });

  test('多轮只读工具调用（全景/查明细/统计/待扣）正确汇总并挂载真实账目', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);

    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return const AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'c1',
              name: 'get_ledger_overview',
              argumentsJson: '{}',
            ),
            AiToolCall(
              id: 'c2',
              name: 'query_entries',
              argumentsJson:
                  '{"from_date":"2026-12-01","to_date":"2026-12-31","category":"餐饮"}',
            ),
            AiToolCall(
              id: 'c3',
              name: 'get_period_stats',
              argumentsJson: '{"period_type":"month","month":"2026-12"}',
            ),
            AiToolCall(
              id: 'c4',
              name: 'list_recurring_bills',
              argumentsJson:
                  '{"from_date":"2026-12-29","to_date":"2027-01-10"}',
            ),
          ],
        );
      }
      final toolMsgs = req.messages.where((m) => m['role'] == 'tool').toList();
      expect(toolMsgs.length, 4);
      final overview = jsonDecode(toolMsgs[0]['content'] as String)
          as Map<String, dynamic>;
      expect(overview['month_expense_yuan'], 46.0);
      expect(overview['month_income_yuan'], 8000.0);
      expect(overview['monthly_baseline_month'], '2026-12');
      expect(overview['monthly_baseline_date'], '2026-12-29');
      expect(overview['monthly_baseline_assets_yuan'], 10000.0);
      expect(overview['monthly_baseline_movable_assets_yuan'], 6000.0);
      expect(overview['locked_assets_breached'], isFalse);
      expect(overview['locked_assets_breach_yuan'], 0.0);
      final entriesJson = jsonDecode(toolMsgs[1]['content'] as String)
          as Map<String, dynamic>;
      expect(entriesJson['total_matched'], 2);
      final recurringJson = jsonDecode(toolMsgs[3]['content'] as String)
          as Map<String, dynamic>;
      expect(recurringJson['pending_count'], 1);
      return const AiCompletionResponse(content: '本月餐饮共 2 笔合计 46 元，明天房租 2500 元待扣。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '复盘一下本月餐饮和待扣',
      transport: transport,
      now: now,
    );

    expect(result.error, isNull);
    expect(result.items.length, 2);
    expect(result.plannedItems.length, 1);
    expect(result.scopeLabel, contains('DeepSeek'));
    expect(result.scopeLabel, contains('财务全景'));
    expect(result.scopeLabel, contains('待扣计划'));
  });

  test('脱敏模式向模型屏蔽商家名与备注，但本地气泡仍保留真实账目', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);
    controller.saveAiConfig(
      controller.aiConfig.copyWith(redactDetails: true),
    );

    String? sentToolJson;
    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return const AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'c1',
              name: 'query_entries',
              argumentsJson: '{"category":"餐饮"}',
            ),
          ],
        );
      }
      final toolMsg = req.messages.firstWhere((m) => m['role'] == 'tool');
      sentToolJson = toolMsg['content'] as String;
      return const AiCompletionResponse(content: '已按脱敏数据完成查询。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '看下餐饮',
      transport: transport,
      now: now,
    );

    expect(sentToolJson, isNotNull);
    expect(sentToolJson, contains('[已脱敏]'));
    expect(sentToolJson, isNot(contains('黄焖鸡米饭')));
    expect(sentToolJson, isNot(contains('私密午饭备注')));
    expect(result.items.any((e) => e.merchant == '黄焖鸡米饭'), isTrue);
  });

  test('写/改/删/计划工具在用户确认前不改库，确认后按勾选精准落库', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);
    final coffee = controller.store
        .allEntries()
        .firstWhere((e) => e.merchant == '瑞幸咖啡');
    final lunch = controller.store
        .allEntries()
        .firstWhere((e) => e.merchant == '黄焖鸡米饭');
    final initialCount = controller.totalCount;

    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return AiCompletionResponse(
          content: '',
          toolCalls: [
            const AiToolCall(
              id: 'add1',
              name: 'propose_add_entries',
              argumentsJson:
                  '{"entries":[{"amount":26,"category":"餐饮","account":"微信","merchant":"兰州拉面","date":"2026-12-29"},{"amount":14,"category":"交通","account":"支付宝","merchant":"滴滴打车","date":"2026-12-29"}]}',
            ),
            AiToolCall(
              id: 'upd1',
              name: 'propose_update_entry',
              argumentsJson:
                  '{"entry_id":${coffee.id},"amount":22,"category":"餐饮","reason":"少算4元"}',
            ),
            AiToolCall(
              id: 'del1',
              name: 'propose_delete_entry',
              argumentsJson:
                  '{"entry_id":${lunch.id},"reason":"重复记录"}',
            ),
            const AiToolCall(
              id: 'rec1',
              name: 'propose_add_recurring_rule',
              argumentsJson:
                  '{"title":"iCloud","amount":21,"category":"通讯","account":"银行卡","frequency":"monthly","day_of_month":15}',
            ),
            const AiToolCall(
              id: 'bad_missing',
              name: 'propose_delete_entry',
              argumentsJson: '{"entry_id":99999}',
            ),
          ],
        );
      }
      final badResp = req.messages
          .where((m) => m['tool_call_id'] == 'bad_missing')
          .first['content'] as String;
      expect(badResp, contains('未找到'));
      return const AiCompletionResponse(content: '草稿已准备好，请确认。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '帮我处理这几笔',
      transport: transport,
      now: now,
    );

    // 确认前数据库完全未变动
    expect(controller.totalCount, initialCount);
    expect(controller.store.byId(coffee.id!)!.amountCents, 1800);
    expect(controller.store.byId(lunch.id!), isNotNull);
    expect(controller.recurringRules.length, 1);

    final batch = result.actionBatch!;
    expect(batch.actions.length, 5);

    // 只勾选第 1 笔新增 + 修改 + 删除 + 定期规则（跳过第 2 笔滴滴打车）
    final selectedIds = {
      batch.actions[0].id,
      batch.actions[2].id,
      batch.actions[3].id,
      batch.actions[4].id,
    };
    final applied = batch.applySelected(controller, selectedIds);
    expect(applied.added, 1);
    expect(applied.updated, 1);
    expect(applied.deleted, 1);
    expect(applied.recurringAdded, 1);

    expect(controller.store.byId(coffee.id!)!.amountCents, 2200);
    expect(controller.store.byId(lunch.id!), isNull);
    expect(
      controller.store.allEntries().any((e) => e.merchant == '兰州拉面'),
      isTrue,
    );
    expect(
      controller.store.allEntries().any((e) => e.merchant == '滴滴打车'),
      isFalse,
    );
    expect(controller.recurringRules.any((r) => r.title == 'iCloud'), isTrue);
  });

  test('非法日期与溢出金额工具参数安全拒绝不崩溃', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);

    String? addToolResult;
    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return const AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'bad',
              name: 'propose_add_entries',
              argumentsJson:
                  '{"entries":[{"amount":999999999999,"category":"餐饮"},{"amount":15,"date":"2026-02-30"}]}',
            ),
          ],
        );
      }
      addToolResult = req.messages.firstWhere((m) => m['role'] == 'tool')['content']
          as String;
      return const AiCompletionResponse(content: '参数有误，请核对。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '记账测试',
      transport: transport,
      now: now,
    );

    expect(addToolResult, contains('error'));
    expect(result.actionBatch, isNull);
  });

  test('识图请求使用 visionModel 与 data URL，且不支持识图时返回中文引导', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);

    final image = AiImageAttachment(
      bytes: Uint8List.fromList([137, 80, 78, 71]),
      mimeType: 'image/png',
      fileName: 'receipt.png',
    );

    final transport = _FakeTransport((req, idx) async {
      expect(req.modelOverride, 'deepseek-vl-test');
      final userMsg = req.messages.last;
      final contentList = userMsg['content'] as List;
      expect(contentList.first['type'], 'image_url');
      expect(
        (contentList.first['image_url'] as Map)['url'] as String,
        startsWith('data:image/png;base64,'),
      );
      throw const AiClientException(
        kind: AiErrorKind.visionUnsupported,
        message: '当前模型暂不支持识图。可以在「AI 小助手设置」里切换或单独填一个视觉模型，或者直接把支付文字复制发给我。',
      );
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '',
      image: image,
      transport: transport,
      now: now,
    );

    expect(result.error?.kind, AiErrorKind.visionUnsupported);
    expect(result.text, contains('暂不支持识图'));
  });

  test('API Key 独立于 SQLite 凭据文件存储，备份文件不包含密钥且恢复后保留设置', () async {
    final tempDir = Directory.systemTemp.createTempSync('jz_ai_key_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final dbPath = p.join(tempDir.path, 'ledger.sqlite');
    final bakPath = p.join(tempDir.path, 'backup.sqlite');
    final store = LedgerStore.open(dbPath);
    final controller = LedgerController(store, now: now);

    const secretKey = 'sk-secret-test-99999';
    controller.saveAiConfig(
      const AiAssistantConfig(
        enabled: true,
        providerId: 'deepseek',
        baseUrl: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        apiKey: secretKey,
        redactDetails: true,
      ),
    );

    // 1. 备份到独立 .sqlite 文件，确认二进制内容中绝不包含 API Key
    store.backupTo(bakPath);
    final backupBytes = File(bakPath).readAsBytesSync();
    final backupAsText = latin1.decode(backupBytes, allowInvalid: true);
    expect(backupAsText, isNot(contains(secretKey)));
    expect(store.readSetting('ai.apiKey'), isNull);

    // 2. 用空设置备份恢复时保留 AI 配置与本机密钥
    final emptyBakPath = p.join(tempDir.path, 'empty_bak.sqlite');
    final emptyStore = LedgerStore.open(emptyBakPath);
    emptyStore.writeSetting('savings.slogan', 'other');
    emptyStore.close();

    store.restoreFrom(
      emptyBakPath,
      keepSettingKeys: {
        'privacy.amountsHidden',
        ...LedgerController.aiSettingKeys,
      },
    );
    controller.reloadAfterRestore();

    expect(controller.aiReady, isTrue);
    expect(controller.aiConfig.apiKey, secretKey);
    expect(controller.aiConfig.redactDetails, isTrue);

    controller.dispose();
  });

  test('DeepSeek 默认模型为 deepseek-flash 且原生支持识图', () {
    const cfg = AiAssistantConfig();
    expect(cfg.providerId, 'deepseek');
    expect(cfg.model, 'deepseek-flash');
    expect(aiPresetById('deepseek').defaultModel, 'deepseek-flash');
    expect(aiPresetById('deepseek').supportsVisionByDefault, isTrue);
  });

  test('工具调用循环原样解析并回传 reasoning_content', () async {
    final parsed = HttpAiChatTransport.parseResponseJsonForTest(
      jsonEncode({
        'choices': [
          {
            'finish_reason': 'tool_calls',
            'message': {
              'role': 'assistant',
              'content': null,
              'reasoning_content': '先查本月财务全景再回答用户。',
              'tool_calls': [
                {
                  'id': 'tc_1',
                  'type': 'function',
                  'function': {
                    'name': 'get_ledger_overview',
                    'arguments': '{}',
                  },
                },
              ],
            },
          },
        ],
      }),
    );
    expect(parsed.reasoningContent, '先查本月财务全景再回答用户。');
    expect(parsed.toolCalls.length, 1);

    final controller = _seed(now: now);
    addTearDown(controller.dispose);

    Map<String, dynamic>? echoedAssistantMsg;
    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return parsed;
      }
      echoedAssistantMsg = req.messages.firstWhere(
        (m) => m['role'] == 'assistant' && m.containsKey('tool_calls'),
      );
      return const AiCompletionResponse(content: '查询完毕。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '本月概况',
      transport: transport,
      now: now,
    );

    expect(result.error, isNull);
    expect(echoedAssistantMsg, isNotNull);
    expect(echoedAssistantMsg!['reasoning_content'], '先查本月财务全景再回答用户。');
  });

  test('get_ledger_overview 跌破不可动底线时准确返回基准与触线字段', () async {
    final controller = _seed(now: now);
    addTearDown(controller.dispose);
    controller.addManual(
      occurredAt: DateTime(2026, 12, 29, 12),
      direction: EntryDirection.expense,
      amountCents: 700000,
      category: '旅行',
      account: '银行卡',
    );

    final transport = _FakeTransport((req, idx) async {
      if (idx == 0) {
        return const AiCompletionResponse(
          content: '',
          toolCalls: [
            AiToolCall(
              id: 'c1',
              name: 'get_ledger_overview',
              argumentsJson: '{}',
            ),
          ],
        );
      }
      final toolMsg = req.messages.firstWhere((m) => m['role'] == 'tool');
      final overview =
          jsonDecode(toolMsg['content'] as String) as Map<String, dynamic>;
      expect(overview['monthly_baseline_month'], '2026-12');
      expect(overview['monthly_baseline_date'], '2026-12-29');
      expect(overview['monthly_baseline_assets_yuan'], 10000.0);
      expect(overview['monthly_baseline_movable_assets_yuan'], 6000.0);
      expect(overview['locked_assets_yuan'], 4000.0);
      expect(overview['total_assets_yuan'], 3000.0);
      expect(overview['movable_assets_yuan'], -1000.0);
      expect(overview['locked_assets_breached'], isTrue);
      expect(overview['locked_assets_breach_yuan'], 1000.0);
      expect(overview['non_essential_cap_yuan'], 300.0);
      return const AiCompletionResponse(content: '已低于不可动底线。');
    });

    final result = await AiAssistantEngine.ask(
      controller: controller,
      rawQuery: '现在还能花吗',
      transport: transport,
      now: now,
    );
    expect(result.error, isNull);
  });
}
