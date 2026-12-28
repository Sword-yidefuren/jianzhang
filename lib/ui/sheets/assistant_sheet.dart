import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../data/recurring_bill.dart';
import '../../domain/ledger_assistant.dart';
import '../../state/ledger_controller.dart';
import '../../state/voice_service.dart';
import '../theme.dart';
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
    ),
  );
}

class _ChatMessage {
  _ChatMessage({
    required this.isUser,
    required this.text,
    this.reply,
    this.rawQuery,
  });

  final bool isUser;
  String text;
  AssistantReply? reply;
  final String? rawQuery;
}

class _AssistantSheet extends StatefulWidget {
  const _AssistantSheet({
    required this.controller,
    required this.initialScope,
    this.initialQuestion,
    this.voiceService,
  });

  final LedgerController controller;
  final AssistantScope initialScope;
  final String? initialQuestion;
  final VoiceService? voiceService;

  @override
  State<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<_AssistantSheet> {
  static const int _maxVisibleItems = 20;

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<_ChatMessage> _messages = [];
  late AssistantScope _scope;
  AssistantRange? _prevRange;
  bool _bgPickerOpen = false;
  late final VoiceService _voice;
  bool _voiceListeningForUs = false;

  @override
  void initState() {
    super.initState();
    _scope = widget.initialScope;
    _voice = widget.voiceService ?? VoiceService.shared;
    _voice.addListener(_onVoiceChanged);
    if (widget.initialQuestion != null &&
        widget.initialQuestion!.trim().isNotEmpty &&
        !widget.controller.amountsHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _send(widget.initialQuestion!);
      });
    }
  }

  @override
  void dispose() {
    _voice.removeListener(_onVoiceChanged);
    if (_voiceListeningForUs && _voice.busy) {
      _voice.cancel();
    }
    _input.dispose();
    _scroll.dispose();
    super.dispose();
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
    if (widget.controller.amountsHidden) return;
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

  void _send(String raw, {AssistantRange? overrideRange}) {
    if (widget.controller.amountsHidden) return;
    final text = raw.trim();
    if (text.isEmpty) return;
    final reply = LedgerAssistant.answer(
      controller: widget.controller,
      rawQuery: text,
      scope: _scope,
      prevRange: overrideRange == null ? _prevRange : null,
      overrideRange: overrideRange,
    );
    if (reply.resolvedRange != null && reply.clarifyOptions == null) {
      _prevRange = reply.resolvedRange;
    }
    setState(() {
      _messages.add(
        _ChatMessage(
          isUser: true,
          text: overrideRange != null ? overrideRange.label : text,
        ),
      );
      _messages.add(
        _ChatMessage(isUser: false, text: reply.text, reply: reply, rawQuery: text),
      );
    });
    _input.clear();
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
    final height = MediaQuery.sizeOf(context).height * 0.86;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final hidden = widget.controller.amountsHidden;
        final isNight = widget.controller.chatBgPreset == 'night';
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accentSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '本机',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                        const Spacer(),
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
                            onPressed: () => setState(() {
                              _messages.clear();
                              _prevRange = null;
                            }),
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
                          ? _buildEmptyView(isNight)
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) =>
                                  _buildMessage(_messages[index], index),
                            ),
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

  Widget _buildEmptyView(bool isNight) {
    final fg = isNight ? Colors.white : AppColors.ink;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
              child: AssistantMark(
                size: 24,
                color: isNight ? Colors.white : AppColors.accent,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '想找哪一笔？',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(_ChatMessage message, int index) {
    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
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
          child: Text(
            message.text,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.onPanel,
              height: 1.45,
            ),
          ),
        ),
      );
    }

    final reply = message.reply;
    final items = reply?.items ?? const <LedgerEntry>[];
    final plannedItems = reply?.plannedItems ?? const <PlannedBillInstance>[];
    final visibleItems = items.length > _maxVisibleItems
        ? items.take(_maxVisibleItems).toList()
        : items;
    final groups = <DateTime, List<LedgerEntry>>{};
    for (final e in visibleItems) {
      final d = dateOnly(e.occurredAt);
      groups.putIfAbsent(d, () => []).add(e);
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12, right: 24),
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
            if (reply != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Text(
                      reply.scopeLabel,
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    const Spacer(),
                    if (reply.clarifyOptions == null &&
                        reply.recordDraft == null)
                      Text(
                        '${items.length + plannedItems.length} 条',
                        style: TextStyle(fontSize: 11, color: AppColors.faint),
                      ),
                  ],
                ),
              ),
            Text(
              message.text,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.ink,
                height: 1.5,
              ),
            ),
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
                      child: Text(opt.label, style: const TextStyle(fontSize: 12)),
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
                          text: '已记入账本：${draft.merchant.isNotEmpty ? draft.merchant : draft.category}。',
                        );
                      });
                      widget.controller.addParsed(draft);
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
    );
  }

  Widget _buildComposer(bool hidden) {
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
              padding: const EdgeInsets.only(left: 13, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('assistant-input'),
                      controller: _input,
                      enabled: !hidden,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => _send(v),
                      decoration: InputDecoration(
                        hintText: hidden
                            ? '验证解锁后可向小助手提问'
                            : '问一笔、结余，或记一笔',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('assistant-voice'),
                    tooltip: '语音输入',
                    visualDensity: VisualDensity.compact,
                    onPressed: hidden ? null : _toggleVoice,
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
            color: hidden
                ? AppColors.accent.withValues(alpha: 0.35)
                : AppColors.accent,
            shape: const CircleBorder(),
            child: InkWell(
              key: const Key('assistant-send'),
              customBorder: const CircleBorder(),
              onTap: hidden ? null : () => _send(_input.text),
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
