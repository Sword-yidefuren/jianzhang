import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../data/recurring_bill.dart';
import '../../domain/ai_assistant_engine.dart';
import '../../domain/ai_client.dart';
import '../../domain/assistant_actions.dart';
import '../../domain/assistant_history_store.dart';
import '../../domain/assistant_suggestions.dart';
import '../../domain/categories.dart';
import '../../domain/ledger_assistant.dart';
import '../../domain/quick_parser.dart';
import '../../state/ledger_controller.dart';
import '../../state/voice_service.dart';
import '../pages/ai_settings_page.dart';
import '../theme.dart';
import '../widgets/assistant_chat_bits.dart';
import '../widgets/assistant_markdown.dart';
import '../widgets/components.dart';
import '../widgets/crane_fab.dart';
import '../widgets/privacy_unlock.dart';
import 'entry_sheet.dart';

Future<void> showAssistantSheet(
  BuildContext context,
  LedgerController controller, {
  AssistantScope initialScope = AssistantScope.all,
  String? initialQuestion,
  VoiceService? voiceService,
  AiChatTransport? aiTransport,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _AssistantSheet(
      controller: controller,
      initialScope: initialScope,
      initialQuestion: initialQuestion,
      voiceService: voiceService,
      aiTransport: aiTransport,
    ),
  );
}

class _ChatMessage {
  _ChatMessage({
    required this.isUser,
    required this.text,
    this.reply,
    this.aiResult,
    this.rawQuery,
    this.imageBytes,
    this.imageAttachment,
    this.hasImage = false,
    this.isAiTurn = false,
    this.restoredAppliedSummary,
    this.isStreaming = false,
    this.reasoning = '',
    this.followUps = const [],
  });

  final bool isUser;
  String text;
  AssistantReply? reply;
  AiAssistantResult? aiResult;
  final String? rawQuery;
  final Uint8List? imageBytes;
  final AiImageAttachment? imageAttachment;
  final bool hasImage;
  final bool isAiTurn;
  final String? restoredAppliedSummary;
  bool isStreaming;
  String reasoning;
  List<String> followUps;
}

class _AssistantSheet extends StatefulWidget {
  const _AssistantSheet({
    required this.controller,
    required this.initialScope,
    this.initialQuestion,
    this.voiceService,
    this.aiTransport,
  });

  final LedgerController controller;
  final AssistantScope initialScope;
  final String? initialQuestion;
  final VoiceService? voiceService;
  final AiChatTransport? aiTransport;

  @override
  State<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<_AssistantSheet> {
  static const int _maxVisibleItems = 20;
  static const int _maxImageBytes = 4 * 1024 * 1024;
  static const String _defaultStreamStatus = '正在翻账本并思考…';

  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];
  final List<AiHistoryTurn> _aiHistory = [];
  final Map<String, AssistantBatchStatus> _batchStatuses = {};
  final Map<String, Set<String>> _batchSelections = {};
  final Map<String, Map<String, ParsedEntry>> _batchEditedEntries = {};
  final Map<String, String> _batchAppliedSummaries = {};

  late AssistantScope _scope;
  AssistantRange? _prevRange;
  bool _bgPickerOpen = false;
  bool _preferLocalMode = false;
  AiImageAttachment? _pendingImage;
  bool _aiBusy = false;
  String _streamStatus = _defaultStreamStatus;
  AiCancelToken? _activeCancelToken;
  late final VoiceService _voice;
  bool _voiceListeningForUs = false;

  bool get _useAi => widget.controller.aiReady && !_preferLocalMode;

  @override
  void initState() {
    super.initState();
    _scope = widget.initialScope;
    _voice = widget.voiceService ?? VoiceService.shared;
    _voice.addListener(_onVoiceChanged);
    _input.addListener(_onInputChanged);
    _restoreHistory();
    if (_messages.isNotEmpty && !widget.controller.amountsHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });
    }
    if (widget.initialQuestion != null &&
        widget.initialQuestion!.trim().isNotEmpty &&
        !widget.controller.amountsHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _send(widget.initialQuestion!);
      });
    }
  }

  void _restoreHistory() {
    final stored = widget.controller.loadAssistantHistory();
    if (stored.isEmpty) return;
    for (final item in stored) {
      final hydrated = <LedgerEntry>[];
      for (final id in item.entryIds) {
        final entry = widget.controller.store.byId(id);
        if (entry != null) hydrated.add(entry);
      }
      if (item.isUser) {
        _messages.add(
          _ChatMessage(
            isUser: true,
            text: item.text,
            rawQuery: item.rawQuery,
            hasImage: item.hasImage,
            isAiTurn: item.isAiTurn,
          ),
        );
        if (item.isAiTurn) {
          _aiHistory.add(
            AiHistoryTurn(
              role: 'user',
              content: item.hasImage ? '[图片] ${item.text}' : item.text,
            ),
          );
        }
      } else if (item.isAiTurn) {
        _messages.add(
          _ChatMessage(
            isUser: false,
            text: item.text,
            rawQuery: item.rawQuery,
            isAiTurn: true,
            restoredAppliedSummary: item.appliedSummary,
            followUps: item.followUps,
            aiResult: AiAssistantResult(
              text: item.text,
              items: hydrated,
              scopeLabel: item.scopeLabel,
              followUps: item.followUps,
            ),
          ),
        );
        _aiHistory.add(
          AiHistoryTurn(role: 'assistant', content: item.text),
        );
      } else {
        _messages.add(
          _ChatMessage(
            isUser: false,
            text: item.text,
            rawQuery: item.rawQuery,
            restoredAppliedSummary: item.appliedSummary,
            reply: AssistantReply(
              text: item.text,
              items: hydrated,
              scopeLabel: item.scopeLabel,
            ),
          ),
        );
      }
    }
  }

  void _persistHistory() {
    final stored = <StoredAssistantMessage>[];
    for (final m in _messages) {
      if (m.isStreaming) continue;
      final aiErr = m.aiResult?.error;
      if (!m.isUser && aiErr != null) continue;
      final batch = m.aiResult?.actionBatch;
      final applied = batch != null &&
              _batchStatuses[batch.id] == AssistantBatchStatus.applied
          ? (_batchAppliedSummaries[batch.id] ?? '已执行所选操作。')
          : m.restoredAppliedSummary;
      final items = m.aiResult?.items ?? m.reply?.items ?? const <LedgerEntry>[];
      final entryIds = <int>[
        for (final e in items)
          if (e.id != null) e.id!,
      ];
      final scopeLabel =
          m.aiResult?.scopeLabel ?? m.reply?.scopeLabel ?? '';
      stored.add(
        StoredAssistantMessage(
          isUser: m.isUser,
          text: m.text,
          scopeLabel: scopeLabel,
          rawQuery: m.rawQuery,
          hasImage:
              m.hasImage || m.imageBytes != null || m.imageAttachment != null,
          entryIds: entryIds,
          appliedSummary: applied,
          isAiTurn: m.isAiTurn,
          followUps: m.followUps,
        ),
      );
    }
    widget.controller.saveAssistantHistory(stored);
  }

  @override
  void dispose() {
    _activeCancelToken?.cancel();
    _voice.removeListener(_onVoiceChanged);
    if (_voiceListeningForUs && _voice.busy) {
      _voice.cancel();
    }
    _input.removeListener(_onInputChanged);
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onVoiceChanged() {
    if (!mounted || !_voiceListeningForUs) return;
    if (_voice.phase == VoicePhase.review) {
      final spoken = _voice.transcript.trim();
      _voiceListeningForUs = false;
      if (spoken.isNotEmpty) {
        _input.text = spoken;
        _send(spoken);
      }
      setState(() {});
    } else if (_voice.phase == VoicePhase.error ||
        _voice.phase == VoicePhase.idle) {
      _voiceListeningForUs = false;
      setState(() {});
    } else {
      setState(() {});
    }
  }

  Future<void> _toggleVoice() async {
    if (widget.controller.amountsHidden || _aiBusy) return;
    if (_voiceListeningForUs && _voice.busy) {
      await _voice.stop();
      return;
    }
    setState(() {
      _voiceListeningForUs = true;
      _bgPickerOpen = false;
    });
    await _voice.start(useSystem: false);
  }

  Future<void> _openAiSettings() async {
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以打开 AI 小助手设置',
    );
    if (!allowed || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AiSettingsPage(
          controller: widget.controller,
          transport: widget.aiTransport,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _pickImageAttachment() async {
    if (widget.controller.amountsHidden || _aiBusy) return;
    if (!_useAi) {
      final goSettings = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('需要开启 AI 模式'),
          content: const Text(
            '发支付或账单截图识图记账需要配置自己的大模型 API Key。配置完成后即可直接发送截图生成记账草稿。',
            style: TextStyle(fontSize: 13.5, height: 1.55),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('暂不'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('去设置'),
            ),
          ],
        ),
      );
      if (goSettings == true && mounted) {
        await _openAiSettings();
      }
      return;
    }

    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择支付或账单截图',
        type: FileType.image,
      );
      if (files.isEmpty) return;
      final picked = files.first;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxImageBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('图片超过 4 MB，请选择更小的截图后再试')),
        );
        return;
      }
      final name = picked.name;
      final ext = p.extension(name).toLowerCase();
      final mime = switch (ext) {
        '.png' => 'image/png',
        '.webp' => 'image/webp',
        '.gif' => 'image/gif',
        _ => 'image/jpeg',
      };
      setState(() {
        _pendingImage = AiImageAttachment(
          bytes: bytes,
          mimeType: mime,
          fileName: name,
        );
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂时无法读取所选图片')));
    }
  }

  Future<void> _pickCustomBackground() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择聊天背景图片',
        type: FileType.image,
      );
      if (files.isEmpty) return;
      final path = files.first.path;
      if (path != null && path.isNotEmpty) {
        widget.controller.setChatBackground('custom', imagePath: path);
        setState(() => _bgPickerOpen = false);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂时无法选择图片')));
    }
  }

  void _cycleScope() {
    setState(() {
      _scope = switch (_scope) {
        AssistantScope.all => AssistantScope.month,
        AssistantScope.month => AssistantScope.day,
        AssistantScope.day => AssistantScope.all,
      };
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _maybeAutoScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final distance =
          _scroll.position.maxScrollExtent - _scroll.position.pixels;
      if (distance < 120) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _rebuildAiHistory() {
    _aiHistory.clear();
    for (var i = 0; i < _messages.length; i++) {
      final msg = _messages[i];
      if (!msg.isUser &&
          msg.isAiTurn &&
          !msg.isStreaming &&
          msg.aiResult?.error == null) {
        _ChatMessage? userMsg;
        for (var j = i - 1; j >= 0; j--) {
          if (_messages[j].isUser) {
            userMsg = _messages[j];
            break;
          }
        }
        if (userMsg != null) {
          final hasImg =
              userMsg.hasImage ||
              userMsg.imageBytes != null ||
              userMsg.imageAttachment != null;
          _aiHistory.add(
            AiHistoryTurn(
              role: 'user',
              content: hasImg ? '[图片] ${userMsg.text}' : userMsg.text,
            ),
          );
          _aiHistory.add(
            AiHistoryTurn(role: 'assistant', content: msg.text),
          );
        }
      }
    }
  }

  void _clearBatchState(String? batchId) {
    if (batchId == null) return;
    _batchStatuses.remove(batchId);
    _batchSelections.remove(batchId);
    _batchEditedEntries.remove(batchId);
    _batchAppliedSummaries.remove(batchId);
  }

  Future<void> _copyMessageText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  bool _canRegenerate(int index) {
    if (index != _messages.length - 1 || _messages.isEmpty) return false;
    final msg = _messages[index];
    if (msg.isUser || msg.isStreaming) return false;
    if (!msg.isAiTurn && msg.aiResult == null) return false;
    final batch = msg.aiResult?.actionBatch;
    if (batch != null &&
        _batchStatuses[batch.id] == AssistantBatchStatus.applied) {
      return false;
    }
    if (msg.restoredAppliedSummary != null) return false;
    if (msg.hasImage && msg.imageAttachment == null) return false;
    if (index > 0 &&
        _messages[index - 1].isUser &&
        _messages[index - 1].hasImage &&
        _messages[index - 1].imageAttachment == null) {
      return false;
    }
    return true;
  }

  bool _canEditResend(int index) {
    final msg = _messages[index];
    if (!msg.isUser || msg.isStreaming) return false;
    for (var i = index + 1; i < _messages.length; i++) {
      if (_messages[i].isUser) return false;
    }
    return true;
  }

  Future<void> _openMessageActions(int index) async {
    if (widget.controller.amountsHidden || _aiBusy) return;
    if (index < 0 || index >= _messages.length) return;
    final msg = _messages[index];
    if (msg.isStreaming) return;

    final canRegen = _canRegenerate(index);
    final canEdit = _canEditResend(index);
    await showAssistantMessageActions(
      context,
      onCopy: () => _copyMessageText(msg.text),
      onRegenerate: canRegen ? () => _regenerateAt(index) : null,
      onEdit: canEdit ? () => _editMessageAt(index) : null,
    );
  }

  void _regenerateAt(int index) {
    if (!_canRegenerate(index)) return;
    final msg = _messages[index];
    final rawQuery = msg.rawQuery ?? '';
    final image = msg.imageAttachment;
    setState(() {
      _clearBatchState(msg.aiResult?.actionBatch?.id);
      _messages.removeAt(index);
      _rebuildAiHistory();
    });
    _persistHistory();
    _sendWithAi(rawQuery, image: image, appendUserMessage: false);
  }

  void _editMessageAt(int index) {
    if (!_canEditResend(index)) return;
    final msg = _messages[index];
    final text = msg.rawQuery ?? msg.text;
    final image = msg.imageAttachment;
    setState(() {
      for (var i = index; i < _messages.length; i++) {
        _clearBatchState(_messages[i].aiResult?.actionBatch?.id);
      }
      _messages.removeRange(index, _messages.length);
      _rebuildAiHistory();
      _input.text = text;
      _input.selection = TextSelection.collapsed(offset: text.length);
      _pendingImage = image;
    });
    _persistHistory();
    _inputFocus.requestFocus();
  }

  void _send(String raw, {AssistantRange? overrideRange}) {
    if (widget.controller.amountsHidden || _aiBusy) return;
    final text = raw.trim();
    final image = overrideRange == null ? _pendingImage : null;
    if (text.isEmpty && image == null) return;

    if (overrideRange == null && _useAi) {
      _sendWithAi(text, image: image);
      return;
    }

    _sendWithLocal(text, overrideRange: overrideRange);
  }

  void _sendWithLocal(String text, {AssistantRange? overrideRange}) {
    if (text.isEmpty) return;
    final reply = LedgerAssistant.answer(
      controller: widget.controller,
      rawQuery: text,
      scope: _scope,
      prevRange: overrideRange == null ? _prevRange : null,
      overrideRange: overrideRange,
      now: widget.controller.now,
    );
    if (reply.resolvedRange != null && reply.clarifyOptions == null) {
      _prevRange = reply.resolvedRange;
    }
    setState(() {
      _messages.add(
        _ChatMessage(
          isUser: true,
          text: overrideRange != null ? overrideRange.label : text,
          rawQuery: text,
        ),
      );
      _messages.add(
        _ChatMessage(
          isUser: false,
          text: reply.text,
          reply: reply,
          rawQuery: text,
        ),
      );
    });
    _persistHistory();
    _input.clear();
    _scrollToBottom();
  }

  Future<void> _sendWithAi(
    String text, {
    AiImageAttachment? image,
    bool appendUserMessage = true,
  }) async {
    final token = AiCancelToken();
    final displayText = text.isNotEmpty ? text : '识别这张账单截图';
    final placeholder = _ChatMessage(
      isUser: false,
      text: '',
      rawQuery: text,
      imageAttachment: image,
      hasImage: image != null,
      isAiTurn: true,
      isStreaming: true,
    );
    setState(() {
      if (appendUserMessage) {
        _messages.add(
          _ChatMessage(
            isUser: true,
            text: displayText,
            rawQuery: text,
            imageBytes: image?.bytes,
            imageAttachment: image,
            hasImage: image != null,
            isAiTurn: true,
          ),
        );
        _input.clear();
        _pendingImage = null;
      }
      _messages.add(placeholder);
      _aiBusy = true;
      _streamStatus = _defaultStreamStatus;
      _activeCancelToken = token;
    });
    _scrollToBottom();

    final result = await AiAssistantEngine.ask(
      controller: widget.controller,
      rawQuery: text,
      history: List.unmodifiable(_aiHistory),
      scope: _scope,
      image: image,
      transport: widget.aiTransport,
      cancelToken: token,
      now: widget.controller.now,
      onStream: (update) {
        if (!mounted || identical(_activeCancelToken, token) == false) return;
        setState(() {
          placeholder.text = update.content;
          placeholder.reasoning = update.reasoning;
          _streamStatus = update.status;
        });
        _maybeAutoScroll();
      },
    );

    if (!mounted) return;
    final batch = result.actionBatch;
    final placeholderIdx = _messages.indexWhere(
      (m) => identical(m, placeholder),
    );
    if (placeholderIdx == -1) {
      setState(() {
        if (identical(_activeCancelToken, token)) {
          _aiBusy = false;
          _activeCancelToken = null;
        }
      });
      return;
    }

    setState(() {
      _aiBusy = false;
      if (identical(_activeCancelToken, token)) {
        _activeCancelToken = null;
      }
      if (batch != null) {
        _batchStatuses[batch.id] = AssistantBatchStatus.pending;
        _batchSelections[batch.id] = batch.actions.map((a) => a.id).toSet();
      }
      _messages[placeholderIdx] = _ChatMessage(
        isUser: false,
        text: result.text,
        aiResult: result,
        rawQuery: text,
        imageAttachment: image,
        hasImage: image != null,
        isAiTurn: result.error == null && !result.lockedBlocked,
        reasoning: result.reasoning,
        followUps: result.followUps,
      );
      if (result.error == null && !result.lockedBlocked) {
        _rebuildAiHistory();
      }
    });
    if (!result.lockedBlocked && result.error == null) {
      _persistHistory();
    }
    _scrollToBottom();
  }

  Future<void> _editDraftEntry(
    String batchId,
    AddEntryAction action,
  ) async {
    final current =
        _batchEditedEntries[batchId]?[action.id] ?? action.entry;
    final updated = await showDialog<ParsedEntry>(
      context: context,
      builder: (_) => _EditDraftDialog(initial: current),
    );
    if (updated == null || !mounted) return;
    setState(() {
      final map = _batchEditedEntries.putIfAbsent(batchId, () => {});
      map[action.id] = updated;
    });
  }

  void _confirmBatch(AssistantActionBatch batch) {
    final selected = _batchSelections[batch.id] ?? const <String>{};
    if (selected.isEmpty) return;
    final edited = _batchEditedEntries[batch.id] ?? const <String, ParsedEntry>{};
    final result = batch.applySelected(
      widget.controller,
      selected,
      editedEntries: edited,
    );
    setState(() {
      _batchStatuses[batch.id] = AssistantBatchStatus.applied;
      _batchAppliedSummaries[batch.id] = result.summary;
    });
    _persistHistory();
  }

  void _dismissBatch(AssistantActionBatch batch) {
    setState(() {
      _batchStatuses[batch.id] = AssistantBatchStatus.dismissed;
    });
  }

  void _clearConversation() {
    _activeCancelToken?.cancel();
    widget.controller.clearAssistantHistory();
    setState(() {
      _messages.clear();
      _aiHistory.clear();
      _batchStatuses.clear();
      _batchSelections.clear();
      _batchEditedEntries.clear();
      _batchAppliedSummaries.clear();
      _prevRange = null;
      _pendingImage = null;
      _aiBusy = false;
      _streamStatus = _defaultStreamStatus;
      _activeCancelToken = null;
    });
  }

  BoxDecoration _stageDecoration() {
    final preset = widget.controller.chatBgPreset;
    final path = widget.controller.chatBgImagePath;
    if (preset == 'custom' && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return BoxDecoration(
          color: AppColors.paper,
          image: DecorationImage(
            image: FileImage(file),
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(
              AppColors.paper.withValues(alpha: AppColors.isDark ? 0.76 : 0.72),
              BlendMode.srcOver,
            ),
          ),
        );
      }
    }
    return switch (preset) {
      'mist' => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.isDark
              ? const [Color(0xFF1A2D24), Color(0xFF131D18)]
              : const [Color(0xFFE1ECE4), Color(0xFFF3F6F2)],
        ),
      ),
      'warm' => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: AppColors.isDark
              ? const [Color(0xFF2D261C), Color(0xFF181613)]
              : const [Color(0xFFF5E9D6), Color(0xFFF8F5EE)],
        ),
      ),
      'night' => const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1F4538), Color(0xFF0E1D18)],
        ),
      ),
      _ => BoxDecoration(color: AppColors.paper),
    };
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    MediaQuery.platformBrightnessOf(context);
    final height = MediaQuery.sizeOf(context).height * 0.88;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final hidden = widget.controller.amountsHidden;
        final isNight = widget.controller.chatBgPreset == 'night';
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        final aiReady = widget.controller.aiReady;
        final modeLabel = _useAi ? widget.controller.aiConfig.providerLabel : '本机';

        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.lineStrong.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
                    child: Row(
                      children: [
                        AssistantMark(
                          size: 20,
                          color: AppColors.accent,
                          iconId: widget.controller.assistantIconId,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '小助手',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          key: const Key('assistant-mode-pill'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: hidden
                              ? null
                              : () {
                                  if (aiReady) {
                                    setState(
                                      () => _preferLocalMode = !_preferLocalMode,
                                    );
                                  } else {
                                    _openAiSettings();
                                  }
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accentSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  modeLabel,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.accent,
                                  ),
                                ),
                                if (aiReady) ...[
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.swap_horiz_rounded,
                                    size: 12,
                                    color: AppColors.accent,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          key: const Key('assistant-ai-settings-btn'),
                          tooltip: 'AI 小助手设置',
                          visualDensity: VisualDensity.compact,
                          onPressed: hidden ? null : _openAiSettings,
                          icon: const Icon(Icons.tune_rounded, size: 19),
                        ),
                        IconButton(
                          tooltip: '换聊天背景',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setState(() => _bgPickerOpen = !_bgPickerOpen),
                          icon: const Icon(Icons.image_outlined, size: 19),
                        ),
                        if (!hidden && _messages.isNotEmpty)
                          IconButton(
                            tooltip: '清空对话',
                            visualDensity: VisualDensity.compact,
                            onPressed: _clearConversation,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                            ),
                          ),
                        IconButton(
                          tooltip: '关闭',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (_bgPickerOpen) _buildBgPicker(),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: _stageDecoration(),
                      child: hidden
                          ? _buildLockedView(isNight)
                          : _messages.isEmpty
                          ? _buildEmptyView(isNight, aiReady)
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) =>
                                  _buildMessage(_messages[index], index),
                            ),
                    ),
                  ),
                  if (!hidden && _aiBusy)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        border: Border(top: BorderSide(color: AppColors.line)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              _streamStatus,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          TextButton(
                            key: const Key('assistant-stop-btn'),
                            onPressed: () => _activeCancelToken?.cancel(),
                            child: const Text('停止'),
                          ),
                        ],
                      ),
                    ),
                  if (!hidden && _voiceListeningForUs && _voice.busy)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        border: Border(top: BorderSide(color: AppColors.line)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 18,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _voice.transcript.isEmpty
                                  ? '正在聆听（${_voice.modeLabel}）…'
                                  : _voice.transcript,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _voice.stop,
                            child: const Text('结束'),
                          ),
                        ],
                      ),
                    ),
                  if (!hidden && _pendingImage != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 8, 12, 4),
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        border: Border(top: BorderSide(color: AppColors.line)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _pendingImage!.bytes,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _pendingImage!.fileName.isNotEmpty
                                  ? _pendingImage!.fileName
                                  : '已附加截图',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '移除图片',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setState(() => _pendingImage = null),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  _buildComposer(hidden),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBgPicker() {
    final current = widget.controller.chatBgPreset;
    const presets = [
      ('plain', '素纸'),
      ('mist', '雾松'),
      ('warm', '暖笺'),
      ('night', '星夜'),
    ];
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (final item in presets) ...[
            ChoiceChip(
              label: Text(item.$2, style: const TextStyle(fontSize: 12)),
              selected: current == item.$1,
              onSelected: (_) => widget.controller.setChatBackground(item.$1),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
          ],
          ActionChip(
            avatar: const Icon(Icons.photo_library_outlined, size: 15),
            label: const Text('自选图片', style: TextStyle(fontSize: 12)),
            onPressed: _pickCustomBackground,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildLockedView(bool isNight) {
    final fg = isNight ? Colors.white : AppColors.ink;
    final sub = isNight ? const Color(0xFFB7CFC3) : AppColors.muted;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isNight
                    ? Colors.white.withValues(alpha: 0.14)
                    : AppColors.accentSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 24,
                color: isNight ? Colors.white : AppColors.accent,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '金额已隐藏',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '为保护隐私，小助手暂不输出任何账目信息',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: sub),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('assistant-unlock-btn'),
              onPressed: () => requestUnlockAmounts(context, widget.controller),
              icon: const Icon(Icons.fingerprint_rounded, size: 18),
              label: const Text('验证解锁'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyView(bool isNight, bool aiReady) {
    final fg = isNight ? Colors.white : AppColors.ink;
    final sub = isNight ? const Color(0xFFB7CFC3) : AppColors.muted;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: isNight
                    ? Colors.white.withValues(alpha: 0.14)
                    : AppColors.accentSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: AssistantMark(
                size: 24,
                color: isNight ? Colors.white : AppColors.accent,
                iconId: widget.controller.assistantIconId,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _useAi ? '有什么想查、想分析，或要记的？' : '想找哪一笔？',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final prompt in buildStarterPrompts(widget.controller.now))
                  ActionChip(
                    label: Text(prompt, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _send(prompt),
                  ),
              ],
            ),
            if (!aiReady) ...[
              const SizedBox(height: 14),
              TextButton(
                key: const Key('assistant-setup-ai-btn'),
                onPressed: _openAiSettings,
                child: Text(
                  '配置 DeepSeek / 大模型，解锁智能复盘与识图记账 →',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: sub),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(_ChatMessage message, int index) {
    final canLongPress =
        !widget.controller.amountsHidden && !_aiBusy && !message.isStreaming;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onLongPress: canLongPress ? () => _openMessageActions(index) : null,
          child: Container(
            margin: const EdgeInsets.only(bottom: 10, left: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (message.imageBytes != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 140),
                      child: Image.memory(
                        message.imageBytes!,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  message.text,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.onPanel,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final reply = message.reply;
    final aiResult = message.aiResult;
    final scopeLabel = aiResult?.scopeLabel ?? reply?.scopeLabel ?? '';
    final items = aiResult?.items ?? reply?.items ?? const <LedgerEntry>[];
    final plannedItems =
        aiResult?.plannedItems ??
        reply?.plannedItems ??
        const <PlannedBillInstance>[];
    final actionBatch = aiResult?.actionBatch;
    final aiError = aiResult?.error;
    final showFollowUps =
        !widget.controller.amountsHidden &&
        !_aiBusy &&
        !message.isStreaming &&
        index == _messages.length - 1 &&
        message.followUps.isNotEmpty;

    final visibleItems = items.length > _maxVisibleItems
        ? items.take(_maxVisibleItems).toList()
        : items;
    final groups = <DateTime, List<LedgerEntry>>{};
    for (final e in visibleItems) {
      final d = dateOnly(e.occurredAt);
      groups.putIfAbsent(d, () => []).add(e);
    }

    final bubble = Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: canLongPress ? () => _openMessageActions(index) : null,
        child: Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: showFollowUps ? 8 : 12, right: 20),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (scopeLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          scopeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ),
                      if ((items.isNotEmpty || plannedItems.isNotEmpty) &&
                          reply?.clarifyOptions == null &&
                          reply?.recordDraft == null)
                        Text(
                          '${items.length + plannedItems.length} 条',
                          style: TextStyle(fontSize: 11, color: AppColors.faint),
                        ),
                    ],
                  ),
                ),
              if (message.reasoning.trim().isNotEmpty) ...[
                ReasoningPanel(text: message.reasoning),
                const SizedBox(height: 8),
              ],
              if (message.isStreaming && message.text.isEmpty)
                Text(
                  _streamStatus,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                )
              else if (aiError != null)
                Text(
                  message.text,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.expense,
                    height: 1.5,
                  ),
                )
              else
                AssistantMarkdown(data: message.text),
            if (actionBatch != null) ...[
              const SizedBox(height: 10),
              _buildActionBatchCard(actionBatch),
            ] else if (message.restoredAppliedSummary != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.incomeSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: AppColors.income,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        message.restoredAppliedSummary!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.income,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (aiError != null && aiError.kind != AiErrorKind.cancelled) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton(
                    key: const Key('ai-retry-btn'),
                    onPressed: _aiBusy
                        ? null
                        : () => _sendWithAi(
                            message.rawQuery ?? '',
                            image: message.imageAttachment,
                            appendUserMessage: false,
                          ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                    ),
                    child: const Text('重试', style: TextStyle(fontSize: 12)),
                  ),
                  if (message.imageAttachment == null &&
                      (message.rawQuery ?? '').trim().isNotEmpty)
                    FilledButton.tonal(
                      key: const Key('ai-fallback-local-btn'),
                      onPressed: _aiBusy
                          ? null
                          : () => _sendWithLocal(message.rawQuery!.trim()),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                      ),
                      child: const Text(
                        '改用本机规则查这句',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  if (aiError.kind == AiErrorKind.authFailed ||
                      aiError.kind == AiErrorKind.visionUnsupported ||
                      aiError.kind == AiErrorKind.invalidConfig)
                    TextButton(
                      onPressed: _openAiSettings,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('去 AI 设置', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ],
            if (items.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Divider(height: 1),
              for (final entry in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Text(
                        dayLabel(entry.key),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          widget.controller.selectDay(entry.key);
                          Navigator.of(context).pop();
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '在时间轴上看',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accent,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: AppColors.accent,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                for (final e in entry.value)
                  EntryTile(
                    entry: e,
                    dense: true,
                    onTap: () => showEntryEditor(
                      context,
                      widget.controller,
                      entry: e,
                    ),
                  ),
              ],
              if (items.length > _maxVisibleItems)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '仅展示最近 $_maxVisibleItems 笔（共 ${items.length} 笔），可在「整月流水」筛选查看',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.faint,
                    ),
                  ),
                ),
            ],
            if (plannedItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Divider(height: 1),
              for (final plan in plannedItems)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Transform.rotate(
                        angle: 0.785398,
                        child: Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: plan.isOverdue
                                  ? AppColors.expense
                                  : AppColors.accent,
                              width: 1.3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.rule.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              '${plan.dueDate.month}月${plan.dueDate.day}日 · ${plan.rule.frequency.label} · ${plan.isOverdue ? '待确认' : '待扣'}',
                              style: TextStyle(
                                fontSize: 11,
                                color: plan.isOverdue
                                    ? AppColors.expense
                                    : AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        Money.format(plan.rule.amountCents),
                        style: AppTheme.numeric(
                          size: 13,
                          weight: FontWeight.w600,
                          color: AppColors.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () {
                          widget.controller.selectDay(plan.dueDate);
                          Navigator.of(context).pop();
                        },
                        child: Text(
                          '在时间轴上看',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (reply?.clarifyOptions != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final opt in reply!.clarifyOptions!)
                    FilledButton.tonal(
                      onPressed: () => _send(
                        message.rawQuery ?? '上个月',
                        overrideRange: opt.range,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: Text(
                        opt.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ] else if (reply?.recordDraft != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () {
                      if (index < 0 || index >= _messages.length) return;
                      final draft = _messages[index].reply?.recordDraft;
                      if (draft == null) return;
                      setState(() {
                        _messages[index] = _ChatMessage(
                          isUser: false,
                          text:
                              '已记入账本：${draft.merchant.isNotEmpty ? draft.merchant : draft.category}。',
                        );
                      });
                      widget.controller.addParsed(draft);
                      _persistHistory();
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('确认记入账本', style: TextStyle(fontSize: 12)),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _messages[index] = _ChatMessage(
                          isUser: false,
                          text: '好的，未写入账本。',
                        );
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('不用了', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ] else if (reply != null && reply.followups.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in reply.followups.take(2))
                    ActionChip(
                      label: Text(f.label, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _send(f.query),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      ),
    );

    if (!showFollowUps) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bubble,
        FollowUpChips(
          items: message.followUps,
          onTap: (prompt) => _send(prompt),
        ),
      ],
    );
  }

  Widget _buildActionBatchCard(AssistantActionBatch batch) {
    final status = _batchStatuses[batch.id] ?? AssistantBatchStatus.pending;
    if (status == AssistantBatchStatus.applied) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.incomeSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: AppColors.income,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _batchAppliedSummaries[batch.id] ?? '已执行所选操作。',
                style: TextStyle(fontSize: 12.5, color: AppColors.income),
              ),
            ),
          ],
        ),
      );
    }
    if (status == AssistantBatchStatus.dismissed) {
      return Text(
        '已取消，未修改账本。',
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      );
    }

    final selected = _batchSelections.putIfAbsent(
      batch.id,
      () => batch.actions.map((a) => a.id).toSet(),
    );
    final selectedActions =
        batch.actions.where((a) => selected.contains(a.id)).toList();
    final allDeletes =
        selectedActions.isNotEmpty &&
        selectedActions.every((a) => a is DeleteEntryAction);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lineStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            batch.summary,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          for (final action in batch.actions)
            _buildPendingActionRow(
              batch.id,
              action,
              selected.contains(action.id),
              (checked) {
                setState(() {
                  if (checked) {
                    selected.add(action.id);
                  } else {
                    selected.remove(action.id);
                  }
                });
              },
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton(
                key: const Key('action-batch-confirm'),
                onPressed: selected.isEmpty ? null : () => _confirmBatch(batch),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      allDeletes ? AppColors.expense : AppColors.accent,
                  foregroundColor: AppColors.onPanel,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(
                  '确认执行所选 (${selected.length})',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              OutlinedButton(
                key: const Key('action-batch-dismiss'),
                onPressed: () => _dismissBatch(batch),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('取消', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingActionRow(
    String batchId,
    AssistantPendingAction action,
    bool isSelected,
    ValueChanged<bool> onChanged,
  ) {
    Widget body;
    switch (action) {
      case AddEntryAction(:final id, :final entry):
        final current = _batchEditedEntries[batchId]?[id] ?? entry;
        final title = current.merchant.isNotEmpty
            ? current.merchant
            : current.category;
        final isIncome = current.direction == EntryDirection.income;
        body = Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    '${current.category} · ${current.account} · ${current.occurredAt.month}月${current.occurredAt.day}日',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${isIncome ? '+' : '-'}${Money.format(current.amountCents)}',
              style: AppTheme.numeric(
                size: 13,
                weight: FontWeight.w600,
                color: isIncome ? AppColors.income : AppColors.ink,
                letterSpacing: -0.2,
              ),
            ),
            IconButton(
              tooltip: '微调',
              visualDensity: VisualDensity.compact,
              onPressed: () => _editDraftEntry(batchId, action),
              icon: Icon(
                Icons.edit_outlined,
                size: 16,
                color: AppColors.muted,
              ),
            ),
          ],
        );
      case UpdateEntryAction(:final before, :final after, :final reason):
        final diffs = <String>[
          if (before.direction != after.direction)
            '类型：${before.direction.label} → ${after.direction.label}',
          if (before.amountCents != after.amountCents)
            '金额：${Money.format(before.amountCents)} → ${Money.format(after.amountCents)}',
          if (before.category != after.category)
            '分类：${before.category} → ${after.category}',
          if (before.account != after.account)
            '账户：${before.account} → ${after.account}',
          if (before.merchant != after.merchant)
            '商家：${before.merchant.isEmpty ? '空' : before.merchant} → ${after.merchant.isEmpty ? '空' : after.merchant}',
          if (before.note != after.note)
            '备注：${before.note.isEmpty ? '空' : before.note} → ${after.note.isEmpty ? '空' : after.note}',
          if (!isSameDay(before.occurredAt, after.occurredAt))
            '日期：${before.occurredAt.month}月${before.occurredAt.day}日 → ${after.occurredAt.month}月${after.occurredAt.day}日',
        ];
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '修改「${before.title}」（${before.occurredAt.month}月${before.occurredAt.day}日）',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            Text(
              diffs.isEmpty ? '无字段变化' : diffs.join(' · '),
              style: TextStyle(fontSize: 11.5, color: AppColors.accent),
            ),
            if (reason.isNotEmpty)
              Text(
                reason,
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
          ],
        );
      case DeleteEntryAction(:final target, :final reason):
        body = Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '删除「${target.title}」',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.expense,
                    ),
                  ),
                  Text(
                    '${target.occurredAt.month}月${target.occurredAt.day}日 · ${target.category}${reason.isNotEmpty ? ' · $reason' : ''}',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              Money.format(target.amountCents),
              style: AppTheme.numeric(
                size: 13,
                weight: FontWeight.w600,
                color: AppColors.expense,
                letterSpacing: -0.2,
              ),
            ),
          ],
        );
      case AddRecurringAction(:final rule):
        final freqDesc = switch (rule.frequency) {
          RecurringFrequency.monthly => '每月 ${rule.dayOfMonth} 日',
          RecurringFrequency.yearly =>
            '每年 ${rule.monthOfYear ?? 1}月${rule.dayOfMonth}日',
          RecurringFrequency.once =>
            '${rule.monthOfYear ?? 1}月${rule.dayOfMonth}日（一次性）',
        };
        body = Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '新建计划「${rule.title}」',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    '$freqDesc · ${rule.category} · ${rule.account}',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              Money.format(rule.amountCents),
              style: AppTheme.numeric(
                size: 13,
                weight: FontWeight.w600,
                color: AppColors.ink,
                letterSpacing: -0.2,
              ),
            ),
          ],
        );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: Checkbox(
              key: Key('action-check-${action.id}'),
              value: isSelected,
              onChanged: (v) => onChanged(v ?? false),
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _buildComposer(bool hidden) {
    final canSend =
        !hidden &&
        !_aiBusy &&
        (_input.text.trim().isNotEmpty || _pendingImage != null);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: hidden ? null : _cycleScope,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.paperDeep,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.line),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _scope.shortLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: hidden ? AppColors.faint : AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 15,
                    color: hidden ? AppColors.faint : AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.lineStrong),
              ),
              padding: const EdgeInsets.only(left: 12, right: 2),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('assistant-input'),
                      controller: _input,
                      focusNode: _inputFocus,
                      enabled: !hidden,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => _send(v),
                      decoration: InputDecoration(
                        hintText: hidden
                            ? '验证解锁后可向小助手提问'
                            : (_useAi ? '问账本、记多笔或发图' : '问一笔、结余，或记一笔'),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('assistant-image-btn'),
                    tooltip: '发支付截图识图记账',
                    visualDensity: VisualDensity.compact,
                    onPressed: hidden || _aiBusy ? null : _pickImageAttachment,
                    icon: Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 19,
                      color: _pendingImage != null
                          ? AppColors.accent
                          : AppColors.muted,
                    ),
                  ),
                  IconButton(
                    key: const Key('assistant-voice'),
                    tooltip: '语音输入',
                    visualDensity: VisualDensity.compact,
                    onPressed: hidden || _aiBusy ? null : _toggleVoice,
                    icon: Icon(
                      _voiceListeningForUs && _voice.busy
                          ? Icons.stop_circle_outlined
                          : Icons.mic_none_rounded,
                      size: 19,
                      color: _voiceListeningForUs && _voice.busy
                          ? AppColors.expense
                          : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 7),
          Material(
            color: canSend
                ? AppColors.accent
                : AppColors.accent.withValues(alpha: 0.35),
            shape: const CircleBorder(),
            child: InkWell(
              key: const Key('assistant-send'),
              customBorder: const CircleBorder(),
              onTap: hidden || _aiBusy ? null : () => _send(_input.text),
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.arrow_upward_rounded,
                  size: 19,
                  color: AppColors.onPanel,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditDraftDialog extends StatefulWidget {
  const _EditDraftDialog({required this.initial});

  final ParsedEntry initial;

  @override
  State<_EditDraftDialog> createState() => _EditDraftDialogState();
}

class _EditDraftDialogState extends State<_EditDraftDialog> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _merchantCtrl;
  late String _category;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: Money.inputValue(widget.initial.amountCents),
    );
    _merchantCtrl = TextEditingController(text: widget.initial.merchant);
    _category = widget.initial.category;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.initial.direction == EntryDirection.expense
        ? expenseCategories
        : incomeCategories;
    return AlertDialog(
      title: const Text('微调待记账目'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _merchantCtrl,
              decoration: const InputDecoration(labelText: '商家 / 标题'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixText: '¥ ',
                labelText: '金额',
                errorText: _amountError,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in cats)
                  ChoiceChip(
                    label: Text(c.name, style: const TextStyle(fontSize: 12)),
                    selected: _category == c.name,
                    onSelected: (_) => setState(() => _category = c.name),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final cents = Money.tryParseToCents(_amountCtrl.text.trim());
            if (cents == null || cents <= 0) {
              setState(() => _amountError = '请输入有效金额');
              return;
            }
            Navigator.of(context).pop(
              widget.initial.copyWith(
                amountCents: cents,
                merchant: _merchantCtrl.text.trim(),
                category: _category,
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
