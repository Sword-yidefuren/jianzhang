import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/categories.dart';
import '../../domain/quick_parser.dart';
import '../../state/ledger_controller.dart';
import '../../state/voice_service.dart';
import '../theme.dart';

class QuickEntry extends StatefulWidget {
  const QuickEntry({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.showDetailedAction = true,
    this.onSaved,
    this.voiceService,
  });

  final LedgerController controller;
  final bool autofocus;
  final bool showDetailedAction;
  final VoidCallback? onSaved;
  final VoiceService? voiceService;

  @override
  State<QuickEntry> createState() => _QuickEntryState();
}

class _QuickEntryState extends State<QuickEntry> with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _focus = FocusNode();
  late final VoiceService _voice;
  ParsedEntry? _parsed;
  bool _ownsSession = false;
  bool _hasUsedVoice = false;
  bool _displayError = false;
  String? _sessionError;
  bool _incompleteReview = false;
  bool _appliedVoice = false;
  bool _holding = false;
  String _draft = '';
  TextSelection _selection = const TextSelection.collapsed(offset: 0);
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _voice = widget.voiceService ?? VoiceService.shared;
    _voice.addListener(_voiceChanged);
    _focus.addListener(_focusChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voice.removeListener(_voiceChanged);
    if (_ownsSession && _voice.busy) unawaited(_voice.cancel());
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs can briefly make the app inactive; still cancel the
    // held gesture so granting permission cannot trigger a late microphone.
    if (state != AppLifecycleState.resumed && _ownsSession && _voice.busy) {
      _holding = false;
      unawaited(_voice.cancel());
    }
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  void _voiceChanged() {
    if (!mounted || !_ownsSession) return;
    final phase = _voice.phase;
    if (phase == VoicePhase.review) {
      if (!_appliedVoice) {
        _appliedVoice = true;
        final start = _selection.isValid
            ? _selection.start.clamp(0, _draft.length)
            : _draft.length;
        final end = _selection.isValid
            ? _selection.end.clamp(start, _draft.length)
            : start;
        final words = _voice.transcript;
        final before = _draft.substring(0, start);
        final after = _draft.substring(end);
        final prefix = before.isNotEmpty && !before.endsWith(' ')
            ? '$before '
            : before;
        final suffix = after.isNotEmpty && !after.startsWith(' ')
            ? ' $after'
            : after;
        final merged = '$prefix$words$suffix';
        _text.value = TextEditingValue(
          text: merged,
          selection: TextSelection.collapsed(
            offset: prefix.length + words.length,
          ),
        );
        _parsed = QuickParser.parse(merged, defaultAccount: '微信');
      }
      _incompleteReview = !_voice.isFinal;
      _displayError = false;
      _sessionError = null;
      _ownsSession = false;
      _holding = false;
    } else if (phase == VoicePhase.error) {
      _displayError = true;
      _sessionError = _voice.error;
      _incompleteReview = false;
      _ownsSession = false;
      _holding = false;
    } else if (phase == VoicePhase.idle) {
      _ownsSession = false;
      _holding = false;
    }
    setState(() {});
  }

  Future<void> _startVoice({bool? useSystem, bool held = false}) async {
    if (_voice.busy) return;
    _holding = held;
    _ownsSession = true;
    _hasUsedVoice = true;
    _displayError = false;
    _sessionError = null;
    _incompleteReview = false;
    _appliedVoice = false;
    _draft = _text.text;
    _selection = _text.selection;
    _focus.unfocus();
    _saveError = null;
    unawaited(HapticFeedback.selectionClick());
    await _voice.start(useSystem: useSystem);
  }

  void _releaseVoice() {
    if (!_holding) return;
    _holding = false;
    unawaited(_voice.stop());
  }

  void _cancelVoice() {
    _holding = false;
    _displayError = false;
    _sessionError = null;
    _incompleteReview = false;
    final shouldCancel = _ownsSession && _voice.busy;
    _ownsSession = false;
    if (shouldCancel) {
      unawaited(_voice.cancel());
    }
    if (mounted) setState(() {});
  }

  void _onChanged(String value) {
    setState(() {
      _saveError = null;
      _displayError = false;
      _sessionError = null;
      _incompleteReview = false;
      _parsed = QuickParser.parse(value, defaultAccount: '微信');
    });
  }

  Future<void> _systemVoice() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('使用系统识别？'),
        content: const Text('系统语音服务可能将声音发送至服务提供方。仅本次应用会话使用此方式，可随时切回本机识别。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('使用系统识别'),
          ),
        ],
      ),
    );
    if (agreed == true && mounted) await _startVoice(useSystem: true);
  }

  void _submit() {
    final parsed = _parsed;
    if (parsed == null || _voice.busy) return;
    try {
      final id = widget.controller.addParsed(parsed);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '已记下 ${parsed.direction.label} ${Money.format(parsed.amountCents)} · ${parsed.category} · ${parsed.account}',
          ),
          duration: const Duration(seconds: 4),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => widget.controller.deleteEntry(id),
          ),
        ),
      );
      _text.clear();
      setState(() {
        _parsed = null;
        _displayError = false;
        _sessionError = null;
        _incompleteReview = false;
      });
      widget.onSaved?.call();
    } catch (_) {
      setState(() => _saveError = '保存失败，文字已保留，请重试');
    }
  }

  Future<String?> _editText(
    String title,
    String value, {
    bool amount = false,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _QuickTextDialog(
      title: title,
      initialValue: value,
      amount: amount,
    ),
  );

  Future<String?> _choose(String title, List<String> values, String current) =>
      showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final value in values)
              ListTile(
                title: Text(value),
                trailing: value == current
                    ? Icon(Icons.check, color: AppColors.accent)
                    : null,
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      );

  Future<void> _editAmount() async {
    final parsed = _parsed;
    if (parsed == null) {
      final result = await _editText('多少钱？', '', amount: true);
      if (result != null && mounted) {
        _text.text = '${_text.text} $result';
        _onChanged(_text.text);
      }
      return;
    }
    final result = await _editText(
      '金额',
      Money.inputValue(parsed.amountCents),
      amount: true,
    );
    if (result != null && mounted) {
      setState(
        () => _parsed = parsed.copyWith(
          amountCents: Money.tryParseToCents(result),
        ),
      );
    }
  }

  Future<void> _editCategory() async {
    final parsed = _parsed!;
    final pool = parsed.direction == EntryDirection.expense
        ? expenseCategories
        : incomeCategories;
    final result = await _choose(
      '分类',
      pool.map((e) => e.name).toList(),
      parsed.category,
    );
    if (result != null && mounted) {
      setState(() => _parsed = parsed.copyWith(category: result));
    }
  }

  Future<void> _editAccount() async {
    final parsed = _parsed!;
    final result = await _choose('账户', [
      '微信',
      '支付宝',
      '银行卡',
      '现金',
      '其他',
    ], parsed.account);
    if (result != null && mounted) {
      setState(() => _parsed = parsed.copyWith(account: result));
    }
  }

  Future<void> _editDate() async {
    final parsed = _parsed!;
    final date = await showDatePicker(
      context: context,
      initialDate: parsed.occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) {
      setState(
        () => _parsed = parsed.copyWith(
          occurredAt: DateTime(
            date.year,
            date.month,
            date.day,
            parsed.occurredAt.hour,
            parsed.occurredAt.minute,
          ),
        ),
      );
    }
  }

  Widget _row(String label, String value, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: TextStyle(fontSize: 13, color: AppColors.muted)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(width: 8),
        Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
      ],
    ),
    onTap: _voice.busy ? null : onTap,
  );

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    final active = _ownsSession && _voice.busy;
    final phase = _ownsSession
        ? _voice.phase
        : (_displayError ? VoicePhase.error : VoicePhase.idle);
    final empty = _text.text.isEmpty;
    final field = TextField(
      key: const Key('quick-entry-input'),
      controller: _text,
      focusNode: _focus,
      autofocus: widget.autofocus,
      readOnly: active,
      enableInteractiveSelection: true,
      minLines: 1,
      maxLines: 3,
      textInputAction: TextInputAction.done,
      decoration: const InputDecoration(
        hintText: '例如：午饭 25 微信',
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      ),
      onChanged: _onChanged,
      onSubmitted: (_) => _submit(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_ownsSession || _displayError || _hasUsedVoice) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  _voice.modeLabel,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              if (_voice.systemMode)
                TextButton(
                  onPressed: active
                      ? null
                      : () {
                          setState(() => _voice.systemMode = false);
                        },
                  child: const Text('切回本机'),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Listener(
          // Gesture arena can lose onLongPressEnd when a child handles the
          // pointer; physical pointer-up must always end a held recording.
          onPointerUp: (_) => _releaseVoice(),
          onPointerCancel: (_) => _cancelVoice(),
          child: GestureDetector(
            onLongPressStart: (!_focus.hasFocus || _holding)
                ? (_) => _startVoice(held: true)
                : null,
            onLongPressEnd: (_) => _releaseVoice(),
            onLongPressMoveUpdate: (event) {
              if (_holding && event.offsetFromOrigin.dy < -48) _cancelVoice();
            },
            onTap: active ? null : () => setState(() => _focus.requestFocus()),
            child: AbsorbPointer(
              absorbing: empty && !_focus.hasFocus || active,
              child: field,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                active ? '上滑取消' : '短按打字，按住说话',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
            Tooltip(
              message: active ? '结束语音' : '说话：轻点开始，或按住',
              child: Listener(
                onPointerUp: (_) => _releaseVoice(),
                onPointerCancel: (_) {
                  if (_holding) _cancelVoice();
                },
                child: GestureDetector(
                  onLongPressStart: (_) => _startVoice(held: true),
                  onLongPressEnd: (_) => _releaseVoice(),
                  onLongPressMoveUpdate: (event) {
                    if (event.offsetFromOrigin.dy < -48) _cancelVoice();
                  },
                  child: IconButton(
                    key: const Key('voice-button'),
                    onPressed: phase == VoicePhase.finalizing
                        ? null
                        : () {
                            if (active) {
                              unawaited(_voice.stop());
                            } else {
                              unawaited(_startVoice());
                            }
                          },
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: Icon(
                      active ? Icons.stop_rounded : Icons.mic_none_rounded,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (active || phase == VoicePhase.error) ...[
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: phase == VoicePhase.error
                    ? AppColors.expenseSoft
                    : AppColors.accentSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    switch (phase) {
                      VoicePhase.preparing =>
                        _voice.slowStart ? '语音服务启动较慢，可以改用键盘' : '正在连接麦克风…',
                      VoicePhase.listening =>
                        _holding ? '请说话 · 松开结束' : '请说话 · 点停止结束',
                      VoicePhase.finalizing => '正在整理最后几个字…',
                      _ => _sessionError ?? _voice.error ?? '没听清，请重试',
                    },
                    style: TextStyle(
                      color: phase == VoicePhase.error
                          ? AppColors.expense
                          : AppColors.accent,
                      fontSize: 13,
                    ),
                  ),
                  if (_voice.transcript.isNotEmpty && active) ...[
                    const SizedBox(height: 8),
                    Text(_voice.transcript),
                  ],
                  Wrap(
                    children: [
                      if (active)
                        TextButton(
                          onPressed: _cancelVoice,
                          child: const Text('取消语音'),
                        ),
                      if (phase == VoicePhase.error)
                        TextButton(
                          onPressed: () => _startVoice(),
                          child: const Text('重试'),
                        ),
                      if (phase == VoicePhase.error && !_voice.systemMode)
                        TextButton(
                          onPressed: _systemVoice,
                          child: const Text('用系统识别'),
                        ),
                      TextButton(
                        onPressed: () {
                          _cancelVoice();
                          _focus.requestFocus();
                        },
                        child: const Text('改用键盘'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (!active && parsed != null) ...[
          _row(
            '金额 · ${parsed.direction.label}',
            Money.format(parsed.amountCents),
            _editAmount,
          ),
          const Divider(),
          _row('分类', parsed.category, _editCategory),
          const Divider(),
          _row(
            parsed.accountWasExplicit ? '账户' : '账户 · 默认',
            parsed.account,
            _editAccount,
          ),
          const Divider(),
          _row(
            parsed.dateWasExplicit ? '日期' : '日期 · 默认',
            dayLabel(parsed.occurredAt),
            _editDate,
          ),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                onPressed: () async {
                  final direction = parsed.direction == EntryDirection.expense
                      ? EntryDirection.income
                      : EntryDirection.expense;
                  final pool = direction == EntryDirection.expense
                      ? expenseCategories
                      : incomeCategories;
                  setState(
                    () => _parsed = parsed.copyWith(
                      direction: direction,
                      category: pool.first.name,
                    ),
                  );
                },
                child: Text(
                  '改为${parsed.direction == EntryDirection.expense ? '收入' : '支出'}',
                ),
              ),
              TextButton(
                onPressed: () async {
                  final note = await _editText('备注', parsed.note);
                  if (note != null && mounted) {
                    setState(() => _parsed = parsed.copyWith(note: note));
                  }
                },
                child: Text(parsed.note.isEmpty ? '补充备注' : '修改备注'),
              ),
            ],
          ),
        ],
        if (!active && parsed == null && !empty)
          Wrap(
            children: [
              TextButton(
                onPressed: () => _focus.requestFocus(),
                child: const Text('核对原文：每次只记一个金额'),
              ),
              TextButton(onPressed: _editAmount, child: const Text('补金额')),
            ],
          ),
        if (_incompleteReview && !active)
          Text(
            '结果尚未完整确认，请核对',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        if (_saveError != null)
          Text(_saveError!, style: TextStyle(color: AppColors.expense)),
        const SizedBox(height: 12),
        Tooltip(
          message: '记下',
          child: FilledButton(
            key: const Key('quick-save'),
            onPressed: parsed == null || active ? null : _submit,
            child: Text(
              parsed == null
                  ? '保存'
                  : '保存${parsed.direction.label} ${Money.format(parsed.amountCents)}',
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickTextDialog extends StatefulWidget {
  const _QuickTextDialog({
    required this.title,
    required this.initialValue,
    required this.amount,
  });

  final String title;
  final String initialValue;
  final bool amount;

  @override
  State<_QuickTextDialog> createState() => _QuickTextDialogState();
}

class _QuickTextDialogState extends State<_QuickTextDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final text = _controller.text.trim();
    if (widget.amount && (Money.tryParseToCents(text) ?? 0) <= 0) {
      setState(() => _error = '请输入大于 0 的金额，最多两位小数');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.amount
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(errorText: _error),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('确定')),
      ],
    );
  }
}
