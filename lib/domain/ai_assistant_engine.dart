import 'dart:convert';
import 'dart:typed_data';

import '../core/dates.dart';
import '../data/ledger_entry.dart';
import '../data/recurring_bill.dart';
import '../state/ledger_controller.dart';
import 'ai_client.dart';
import 'ai_ledger_tools.dart';
import 'assistant_actions.dart';
import 'assistant_suggestions.dart';
import 'categories.dart';
import 'ledger_assistant.dart';

class AiImageAttachment {
  const AiImageAttachment({
    required this.bytes,
    required this.mimeType,
    required this.fileName,
  });

  final Uint8List bytes;
  final String mimeType;
  final String fileName;

  String toDataUrl() => 'data:$mimeType;base64,${base64Encode(bytes)}';
}

class AiHistoryTurn {
  const AiHistoryTurn({required this.role, required this.content});

  final String role; // 'user' | 'assistant'
  final String content;
}

class AiStreamUpdate {
  const AiStreamUpdate({
    required this.content,
    required this.reasoning,
    required this.status,
  });

  final String content;
  final String reasoning;
  final String status;
}

class AiAssistantResult {
  const AiAssistantResult({
    required this.text,
    this.items = const [],
    this.plannedItems = const [],
    this.actionBatch,
    this.scopeLabel = '',
    this.lockedBlocked = false,
    this.error,
    this.followUps = const [],
    this.reasoning = '',
    this.stopped = false,
  });

  final String text;
  final List<LedgerEntry> items;
  final List<PlannedBillInstance> plannedItems;
  final AssistantActionBatch? actionBatch;
  final String scopeLabel;
  final bool lockedBlocked;
  final AiClientException? error;
  final List<String> followUps;
  final String reasoning;
  final bool stopped;
}

/// 混合 AI 账本管家引擎：隐藏金额硬阻断、工具调用多轮取数、写操作仅产出确认卡片。
class AiAssistantEngine {
  const AiAssistantEngine._();

  static const int _maxToolRounds = 5;
  static const int _maxHistoryTurns = 10;

  static Future<AiAssistantResult> ask({
    required LedgerController controller,
    required String rawQuery,
    List<AiHistoryTurn> history = const [],
    AssistantScope scope = AssistantScope.all,
    AiImageAttachment? image,
    AiChatTransport? transport,
    AiCancelToken? cancelToken,
    void Function(AiStreamUpdate update)? onStream,
    DateTime? now,
  }) async {
    // 隐私锁最高优先级：绝对禁止发起任何外网请求或输出账目信息。
    if (controller.amountsHidden) {
      return const AiAssistantResult(
        text: '金额已隐藏，验证解锁后小助手才能查询账本或调用 AI。',
        lockedBlocked: true,
        scopeLabel: '已锁定',
      );
    }

    final config = controller.aiConfig;
    if (!config.isConfigured) {
      return AiAssistantResult(
        text: 'AI 小助手尚未配置完成，请先到「AI 小助手设置」填写 API Key 并开启。',
        scopeLabel: '未配置',
        error: const AiClientException(
          kind: AiErrorKind.invalidConfig,
          message: 'AI 小助手尚未配置完成，请先到「AI 小助手设置」填写 API Key 并开启。',
        ),
      );
    }

    final currentNow = now ?? DateTime.now();
    final ctx = AiToolExecutionContext(
      controller: controller,
      now: currentNow,
      redactDetails: config.redactDetails,
    );
    final client = transport ?? const HttpAiChatTransport();
    final trimmedQuery = rawQuery.trim();
    final userText = trimmedQuery.isNotEmpty
        ? trimmedQuery
        : '请识别这张支付或账单截图，提取金额、商家、日期、账户与分类，并生成记账草稿供我确认。';

    final messages = <Map<String, dynamic>>[
      {
        'role': 'system',
        'content': _buildSystemPrompt(
          now: currentNow,
          selectedDay: controller.selectedDay,
          scope: scope,
          redactDetails: config.redactDetails,
        ),
      },
      for (final turn in history.length > _maxHistoryTurns
          ? history.sublist(history.length - _maxHistoryTurns)
          : history)
        {'role': turn.role, 'content': turn.content},
      if (image != null)
        {
          'role': 'user',
          'content': [
            {
              'type': 'image_url',
              'image_url': {'url': image.toDataUrl()},
            },
            {'type': 'text', 'text': userText},
          ],
        }
      else
        {'role': 'user', 'content': userText},
    ];

    final modelOverride =
        image != null ? config.effectiveVisionModel : config.model.trim();

    final streamingClient =
        onStream != null && client is AiStreamingChatTransport ? client : null;
    var currentContent = '';
    var currentReasoning = '';
    var lastReasoning = '';

    Future<AiCompletionResponse> callCompletion({
      required List<Map<String, dynamic>> reqMessages,
      List<Map<String, dynamic>>? tools,
      String initialStatus = '正在思考…',
    }) async {
      currentContent = '';
      currentReasoning = '';
      if (streamingClient == null) {
        return client.createChatCompletion(
          config: config,
          messages: reqMessages,
          tools: tools,
          modelOverride: modelOverride,
          cancelToken: cancelToken,
        );
      }

      onStream!(
        AiStreamUpdate(
          content: '',
          reasoning: '',
          status: initialStatus,
        ),
      );
      return streamingClient.streamChatCompletion(
        config: config,
        messages: reqMessages,
        tools: tools,
        modelOverride: modelOverride,
        cancelToken: cancelToken,
        onContent: (delta) {
          currentContent += delta;
          onStream(
            AiStreamUpdate(
              content: stripFollowUpForDisplay(currentContent),
              reasoning: currentReasoning,
              status: '正在输出…',
            ),
          );
        },
        onReasoning: (delta) {
          currentReasoning += delta;
          onStream(
            AiStreamUpdate(
              content: stripFollowUpForDisplay(currentContent),
              reasoning: currentReasoning,
              status: currentContent.isNotEmpty ? '正在输出…' : '正在思考…',
            ),
          );
        },
      );
    }

    try {
      String finalContent = '';
      var rounds = 0;
      var nextStatus = '正在思考…';

      while (rounds < _maxToolRounds) {
        final response = await callCompletion(
          reqMessages: messages,
          tools: AiLedgerTools.toolDefinitions,
          initialStatus: nextStatus,
        );
        final roundReasoning = response.reasoningContent ?? currentReasoning;
        if (roundReasoning.isNotEmpty) {
          lastReasoning = roundReasoning;
        }

        if (response.toolCalls.isEmpty) {
          finalContent = response.content.trim();
          break;
        }

        messages.add({
          'role': 'assistant',
          'content': response.content.isEmpty ? null : response.content,
          if (response.reasoningContent != null)
            'reasoning_content': response.reasoningContent,
          'tool_calls': [
            for (final tc in response.toolCalls) tc.toOpenAiMap(),
          ],
        });

        for (final tc in response.toolCalls) {
          final toolResult = AiLedgerTools.execute(
            name: tc.name,
            argumentsJson: tc.argumentsJson,
            context: ctx,
          );
          messages.add({
            'role': 'tool',
            'tool_call_id': tc.id,
            'content': toolResult,
          });
        }
        nextStatus = ctx.toolSummaryTags.isEmpty
            ? '已查账本，正在思考…'
            : '已查${ctx.toolSummaryTags.last}，正在思考…';
        rounds++;
      }

      if (finalContent.isEmpty && rounds >= _maxToolRounds) {
        final summaryResp = await callCompletion(
          reqMessages: messages,
          tools: null,
          initialStatus: nextStatus,
        );
        final roundReasoning = summaryResp.reasoningContent ?? currentReasoning;
        if (roundReasoning.isNotEmpty) {
          lastReasoning = roundReasoning;
        }
        finalContent = summaryResp.content.trim();
      }

      final extracted = extractFollowUps(finalContent);
      var displayBody = extracted.body;
      if (displayBody.isEmpty) {
        displayBody = ctx.pendingActions.isNotEmpty
            ? '已整理好操作草稿，请核对下方确认卡片。'
            : '已查询完成，暂未生成说明文字。';
      }

      final batch = ctx.pendingActions.isNotEmpty
          ? AssistantActionBatch(
              id: 'batch_${currentNow.millisecondsSinceEpoch}',
              summary: AssistantActionBatch.buildSummary(ctx.pendingActions),
              actions: List.unmodifiable(ctx.pendingActions),
            )
          : null;

      final scopeLabel = ctx.toolSummaryTags.isEmpty
          ? config.providerLabel
          : '${config.providerLabel} · ${ctx.toolSummaryTags.join('、')}';

      return AiAssistantResult(
        text: displayBody,
        items: List.unmodifiable(ctx.referencedEntries),
        plannedItems: List.unmodifiable(ctx.referencedPlanned),
        actionBatch: batch,
        scopeLabel: scopeLabel,
        followUps: extracted.followUps,
        reasoning: lastReasoning,
      );
    } on AiClientException catch (e) {
      if (e.kind == AiErrorKind.cancelled && currentContent.trim().isNotEmpty) {
        final partialBody = stripFollowUpForDisplay(currentContent).trimRight();
        final stoppedText = partialBody.isEmpty
            ? '*（已停止生成）*'
            : '$partialBody\n\n*（已停止生成）*';
        final scopeLabel = ctx.toolSummaryTags.isEmpty
            ? '${config.providerLabel} · 已停止'
            : '${config.providerLabel} · ${ctx.toolSummaryTags.join('、')} · 已停止';
        return AiAssistantResult(
          text: stoppedText,
          items: List.unmodifiable(ctx.referencedEntries),
          plannedItems: List.unmodifiable(ctx.referencedPlanned),
          actionBatch: null,
          scopeLabel: scopeLabel,
          reasoning: lastReasoning.isNotEmpty
              ? lastReasoning
              : currentReasoning,
          stopped: true,
        );
      }
      return AiAssistantResult(
        text: e.message,
        scopeLabel: '${config.providerLabel} · 请求未完成',
        error: e,
      );
    }
  }

  static String _buildSystemPrompt({
    required DateTime now,
    required DateTime selectedDay,
    required AssistantScope scope,
    required bool redactDetails,
  }) {
    final expenseNames = expenseCategories.map((c) => c.name).join('、');
    final incomeNames = incomeCategories.map((c) => c.name).join('、');
    final scopeHint = switch (scope) {
      AssistantScope.day => '当前筛选范围偏向时间轴选中的 ${compactDate(selectedDay)}',
      AssistantScope.month =>
        '当前筛选范围偏向 ${selectedDay.year}年${selectedDay.month}月',
      AssistantScope.all => '当前未限制日期范围，请结合用户描述自行推断',
    };
    return '''你是「简账」App 的本机账本管家，用简体中文、简洁克制、接地气的语气回答。
今天日期：${compactDate(now)}（${weekdayLabel(now)}）。
时间轴选中日期：${compactDate(selectedDay)}。
$scopeHint。
可选支出分类：$expenseNames。
可选收入分类：$incomeNames。
常见账户：微信、支付宝、银行卡、现金、其他。
脱敏模式：${redactDetails ? '已开启（商家名与备注不会传给你，显示为 [已脱敏]）' : '未开启'}。

严格原则：
1. 绝不编造金额或账目，涉及事实/汇总/总资产/非刚需额度/待扣计划时必须先调用工具查询。
2. 所有写/改/删操作都不会直接落库，你只能调用 propose_* 工具生成确认卡片，并提醒用户核对点击确认。
3. 用户要修改或删除已有账目时，先调用 query_entries 找到准确的 entry_id，再调用 propose_update_entry 或 propose_delete_entry。
4. 用户说一段包含多笔消费/收入的话，或发送支付/账单截图时，提取金额、方向、日期、商家、账户、分类后调用 propose_add_entries 批量生成草稿。
5. 回答适合手机小屏阅读，可用简洁 Markdown（小标题、加粗、短列表、行内代码）排版，表格最多 3~4 列，不要多余客套。
6. 回答末尾可另起一行输出「〔追问〕问题1｜问题2｜问题3」，给出 2~3 个用户最可能接着问的简短问题（每个不超过 14 个字，要能直接发给你）；只在有价值时输出，生成确认卡片时可省略。''';
  }
}
