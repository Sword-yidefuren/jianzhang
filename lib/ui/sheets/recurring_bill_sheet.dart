import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/recurring_bill.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import '../widgets/privacy_unlock.dart';

const _recurringAccounts = ['微信', '支付宝', '银行卡', '现金', '其他'];

String plannedStatusLabel(PlannedBillInstance item, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  return switch (item.status) {
    PlannedBillStatus.overdue => '待确认',
    PlannedBillStatus.paid => '已关联实付',
    PlannedBillStatus.skipped => '已跳过',
    PlannedBillStatus.pending =>
      isSameDay(item.dueDate, today) ? '今日待扣' : '待扣',
  };
}

String recurringScheduleHint(RecurringRule rule) {
  return switch (rule.frequency) {
    RecurringFrequency.monthly => '每月 ${rule.dayOfMonth} 号',
    RecurringFrequency.yearly =>
      '每年 ${rule.monthOfYear ?? rule.startDate.month}月${rule.dayOfMonth}日',
    RecurringFrequency.once =>
      '仅 ${rule.startDate.month}月${rule.startDate.day}日一次',
  };
}

Future<void> showRecurringBillSheet(
  BuildContext context,
  LedgerController controller, {
  RecurringRule? rule,
  DateTime? initialDate,
}) async {
  if (rule != null) {
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      controller,
      reason: '验证身份以编辑待扣计划',
    );
    if (!allowed || !context.mounted) return;
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: _RecurringBillSheet(
        controller: controller,
        rule: rule,
        initialDate: initialDate,
      ),
    ),
  );
}

class _RecurringBillSheet extends StatefulWidget {
  const _RecurringBillSheet({
    required this.controller,
    this.rule,
    this.initialDate,
  });

  final LedgerController controller;
  final RecurringRule? rule;
  final DateTime? initialDate;

  @override
  State<_RecurringBillSheet> createState() => _RecurringBillSheetState();
}

class _RecurringBillSheetState extends State<_RecurringBillSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late RecurringFrequency _frequency;
  late DateTime _date;
  late String _category;
  late String _account;
  String? _titleError;
  String? _amountError;
  bool _saving = false;

  bool get _editing => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _titleController = TextEditingController(text: rule?.title ?? '');
    _amountController = TextEditingController(
      text: rule == null ? '' : Money.inputValue(rule.amountCents),
    );
    _noteController = TextEditingController(text: rule?.note ?? '');
    _frequency = rule?.frequency ?? RecurringFrequency.monthly;
    _date = dateOnly(rule?.startDate ?? widget.initialDate ?? DateTime.now());
    _category = rule?.category ?? '娱乐';
    if (!expenseCategories.any((c) => c.name == _category)) {
      _category = expenseCategories.first.name;
    }
    _account = rule?.account ?? '微信';
    if (!_recurringAccounts.contains(_account)) {
      _account = _recurringAccounts.first;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final firstDate = DateTime(2020, 1, 1);
    final lastDate = DateTime(2100, 12, 31);
    final initialDate = _date.isBefore(firstDate)
        ? firstDate
        : (_date.isAfter(lastDate) ? lastDate : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      locale: const Locale('zh', 'CN'),
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  String _dateRuleHint() {
    return switch (_frequency) {
      RecurringFrequency.monthly => '每月 ${_date.day} 号扣款（小月自动取月末）',
      RecurringFrequency.yearly =>
        '每年 ${_date.month}月${_date.day}日 扣款（平年自动取月末）',
      RecurringFrequency.once =>
        '仅 ${_date.year}年${_date.month}月${_date.day}日 提醒一次',
    };
  }

  void _save() {
    if (_saving) return;
    final title = _titleController.text.trim();
    final cents = Money.tryParseToCents(_amountController.text.trim());
    setState(() {
      _titleError = title.isEmpty ? '请填写名称' : null;
      _amountError = (cents == null || cents <= 0) ? '请输入大于 0 的金额' : null;
    });
    if (_titleError != null || _amountError != null) return;
    _saving = true;

    final now = DateTime.now();
    final existing = widget.rule;
    if (existing == null) {
      widget.controller.addRecurringRule(
        RecurringRule(
          title: title,
          amountCents: cents!,
          category: _category,
          account: _account,
          frequency: _frequency,
          dayOfMonth: _date.day,
          monthOfYear: _frequency == RecurringFrequency.yearly
              ? _date.month
              : null,
          startDate: _date,
          active: true,
          note: _noteController.text.trim(),
          createdAt: now,
          updatedAt: now,
        ),
      );
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(SnackBar(content: Text('已添加计划「$title」')));
    } else {
      widget.controller.updateRecurringRule(
        existing.copyWith(
          title: title,
          amountCents: cents!,
          category: _category,
          account: _account,
          frequency: _frequency,
          dayOfMonth: _date.day,
          monthOfYear: _frequency == RecurringFrequency.yearly
              ? _date.month
              : null,
          clearMonthOfYear: _frequency != RecurringFrequency.yearly,
          startDate: _date,
          note: _noteController.text.trim(),
          updatedAt: now,
        ),
      );
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(SnackBar(content: Text('已更新计划「$title」')));
    }
  }

  Future<void> _deleteRule() async {
    final existing = widget.rule;
    if (existing?.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除「${existing!.title}」？',
      message: '删除后不再产生未来待扣；此前已记为实付的历史账目不会被删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    widget.controller.deleteRecurringRule(existing.id!);
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(const SnackBar(content: Text('已删除计划')));
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final existing = widget.rule;
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.lineStrong.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _editing ? '编辑计划' : '新建待扣计划',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                children: [
                  TextField(
                    key: const Key('recurring-title-input'),
                    controller: _titleController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: '名称',
                      hintText: '例如：音乐会员、视频年费、房租',
                      errorText: _titleError,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('recurring-amount-input'),
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: '预计金额',
                      prefixText: '¥ ',
                      hintText: '0.00',
                      errorText: _amountError,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '重复频率',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final freq in RecurringFrequency.values)
                        _ChoicePill(
                          key: Key('recurring-freq-${freq.storageValue}'),
                          label: freq.label,
                          selected: _frequency == freq,
                          onTap: () => setState(() => _frequency = freq),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '扣款日期',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  compactDate(_date),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _dateRuleHint(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: AppColors.faint,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '分类',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in expenseCategories)
                        _ChoicePill(
                          label: cat.name,
                          selected: _category == cat.name,
                          onTap: () => setState(() => _category = cat.name),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '账户',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final acc in _recurringAccounts)
                        _ChoicePill(
                          label: acc,
                          selected: _account == acc,
                          onTap: () => setState(() => _account = acc),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _noteController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: '备注（可选）',
                      hintText: '例如：自动续费账号或取消提醒',
                    ),
                  ),
                  if (_editing && existing != null) ...[
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            widget.controller.toggleRecurringRuleActive(
                              existing.id!,
                              !existing.active,
                            );
                            Navigator.of(context).pop();
                          },
                          icon: Icon(
                            existing.active
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 18,
                          ),
                          label: Text(existing.active ? '暂停计划' : '恢复计划'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.expense,
                            side: BorderSide(color: AppColors.expense),
                          ),
                          onPressed: _deleteRule,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('删除计划'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('recurring-save-btn'),
                  onPressed: _saving ? null : _save,
                  child: Text(_editing ? '保存修改' : '保存计划'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentSoft : AppColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

/// 记为实付：可微调本期金额和账户，写入 1 笔真实支出并关联当前期次。
Future<void> showMarkPlannedPaidDialog(
  BuildContext context,
  LedgerController controller,
  PlannedBillInstance instance,
) async {
  final allowed = await verifyForHiddenSensitiveAction(
    context,
    controller,
    reason: '验证身份以核对并记为实付',
  );
  if (!allowed || !context.mounted) return;
  final result = await showDialog<({int cents, String account})>(
    context: context,
    builder: (dialogContext) => _MarkPlannedPaidDialog(instance: instance),
  );
  if (result == null || !context.mounted) return;
  controller.markPlannedBillPaid(
    instance,
    amountCents: result.cents,
    account: result.account,
  );
  final hidden = controller.amountsHidden;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        hidden
            ? '已记为实付：${instance.rule.title}'
            : '已记为实付：${instance.rule.title} ${Money.format(result.cents)}',
      ),
    ),
  );
}

class _MarkPlannedPaidDialog extends StatefulWidget {
  const _MarkPlannedPaidDialog({required this.instance});

  final PlannedBillInstance instance;

  @override
  State<_MarkPlannedPaidDialog> createState() => _MarkPlannedPaidDialogState();
}

class _MarkPlannedPaidDialogState extends State<_MarkPlannedPaidDialog> {
  late final TextEditingController _amountController;
  late String _account;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: Money.inputValue(widget.instance.rule.amountCents),
    );
    _account = widget.instance.rule.account;
    if (!_recurringAccounts.contains(_account)) {
      _account = _recurringAccounts.first;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final instance = widget.instance;
    return AlertDialog(
      title: Text('记为实付 · ${instance.rule.title}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '期次日期：${compactDate(instance.dueDate)}（写入后本期待扣会转为已关联实付，不会重复计算）',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '实付金额',
                prefixText: '¥ ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final acc in _recurringAccounts)
                  _ChoicePill(
                    label: acc,
                    selected: _account == acc,
                    onTap: () => setState(() => _account = acc),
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
            final cents = Money.tryParseToCents(_amountController.text.trim());
            if (cents == null || cents <= 0) {
              setState(() => _error = '请输入大于 0 的金额');
              return;
            }
            Navigator.of(context).pop((cents: cents, account: _account));
          },
          child: const Text('确认记账'),
        ),
      ],
    );
  }
}

/// 关联已有账目：优先按同金额、同分类、日期相近排序，避免导入后重复记账。
Future<void> showLinkExistingEntrySheet(
  BuildContext context,
  LedgerController controller,
  PlannedBillInstance instance,
) {
  final candidates = controller.candidateMatchesForPlanned(instance);
  final hidden = controller.amountsHidden;
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
      ),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.lineStrong.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '关联已有账目 · ${instance.rule.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                child: Text(
                  '前后 7 天内没有可关联的未绑定支出，可以直接「记为实付」。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: AppColors.muted,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  itemCount: candidates.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, indent: 44),
                  itemBuilder: (context, index) {
                    final entry = candidates[index];
                    return EntryTile(
                      entry: entry,
                      dense: true,
                      hideAmount: hidden,
                      onTap: () {
                        if (entry.id == null) return;
                        controller.linkPlannedBillToEntry(instance, entry.id!);
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        Navigator.of(sheetContext).pop();
                        messenger?.showSnackBar(
                          SnackBar(
                            content: Text(
                              '已关联「${entry.title}」到${instance.rule.title}',
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
