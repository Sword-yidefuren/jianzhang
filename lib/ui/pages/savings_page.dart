import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import '../widgets/privacy_unlock.dart';

class SavingsPage extends StatelessWidget {
  const SavingsPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  Widget build(BuildContext context) {
    final month = controller.currentMonth;
    final monthNet = controller.currentMonthNetCents;
    final yearNet = controller.currentYearNetCents;
    final hidden = controller.amountsHidden;
    return PageScrollBody(
      children: [
        const PageHeader(title: '资产'),
        const SizedBox(height: 24),
        _SloganCard(
          slogan: controller.savingsSlogan,
          onTap: () => _editSlogan(context),
        ),
        const SizedBox(height: 16),
        _SavingsHero(
          label: '${month.year}年${month.month}月已存',
          caption: '本月收入减去支出后的结余',
          amountCents: monthNet,
          goalCents: controller.monthGoalCents,
          hidden: hidden,
          onEdit: () => _editGoal(context, isYear: false),
        ),
        const SizedBox(height: 16),
        _SavingsHero(
          label: '${month.year}年已存',
          caption: '今年累计收入减去支出',
          amountCents: yearNet,
          goalCents: controller.yearGoalCents,
          hidden: hidden,
          onEdit: () => _editGoal(context, isYear: true),
          compact: true,
        ),
        const SizedBox(height: 16),
        _AssetsCard(
          controller: controller,
          hidden: hidden,
          onEdit: () => _editTotalAssets(context),
          onEditCategories: () => _editNonEssentialCategories(context),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '存钱目标',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    controller.monthGoalCents == 0 &&
                            controller.yearGoalCents == 0
                        ? '还没有设置'
                        : '点数字修改',
                    style: TextStyle(fontSize: 12, color: AppColors.faint),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _GoalRow(
                label: '本月目标',
                subtitle: monthLabel(month),
                cents: controller.monthGoalCents,
                hidden: hidden,
                onTap: () => _editGoal(context, isYear: false),
              ),
              const Divider(height: 22),
              _GoalRow(
                label: '全年目标',
                subtitle: '${month.year}年',
                cents: controller.yearGoalCents,
                hidden: hidden,
                onTap: () => _editGoal(context, isYear: true),
              ),
              const SizedBox(height: 8),
              Text(
                '存钱数字就是首页的结余，不会另外复制一笔账。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: AppColors.faint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _editSlogan(BuildContext context) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _SloganDialog(initialValue: controller.savingsSlogan),
    );
    if (value == null) return;
    controller.setSavingsSlogan(value);
  }

  Future<void> _editGoal(BuildContext context, {required bool isYear}) async {
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      controller,
      reason: '验证身份以修改存钱目标',
    );
    if (!allowed || !context.mounted) return;
    final current = isYear
        ? controller.yearGoalCents
        : controller.monthGoalCents;
    final value = await showDialog<int>(
      context: context,
      builder: (_) => _AmountInputDialog(
        title: isYear ? '设置全年存钱目标' : '设置本月存钱目标',
        labelText: '目标金额',
        hintText: '例如 3000',
        initialCents: current,
        allowZero: false,
      ),
    );
    if (value == null) return;
    if (isYear) {
      controller.setYearGoal(value);
    } else {
      controller.setMonthGoal(value);
    }
  }

  Future<void> _editTotalAssets(BuildContext context) async {
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      controller,
      reason: '验证身份以核对总资产',
    );
    if (!allowed || !context.mounted) return;
    final result = await showDialog<({int cents, bool updateBaseline})>(
      context: context,
      builder: (_) => _TotalAssetsDialog(
        initialCents: controller.totalAssetsCents,
        showUpdateBaselineOption: controller.hasTotalAssets,
      ),
    );
    if (result == null) return;
    controller.setTotalAssets(
      result.cents,
      updateMonthlyBaseline: result.updateBaseline,
    );
  }

  Future<void> _editNonEssentialCategories(BuildContext context) async {
    final selected = {...controller.nonEssentialCategories};
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('非刚需支出分类'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '勾选的支出分类会计入本月非刚需额度统计。',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in expenseCategories)
                      FilterChip(
                        label: Text(category.name),
                        selected: selected.contains(category.name),
                        onSelected: (value) => setDialogState(() {
                          if (value) {
                            selected.add(category.name);
                          } else {
                            selected.remove(category.name);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      controller.setNonEssentialCategories(selected);
    }
  }
}

class _SloganCard extends StatelessWidget {
  const _SloganCard({required this.slogan, required this.onTap});

  final String slogan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasSlogan = slogan.isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Icon(Icons.flag_outlined, size: 18, color: AppColors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hasSlogan ? slogan : '添加存钱备注',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: hasSlogan ? 15 : 14,
                  fontWeight: hasSlogan ? FontWeight.w600 : FontWeight.w500,
                  height: 1.45,
                  color: hasSlogan ? AppColors.ink : AppColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              hasSlogan ? Icons.edit_outlined : Icons.add_rounded,
              size: 17,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _SavingsHero extends StatelessWidget {
  const _SavingsHero({
    required this.label,
    required this.caption,
    required this.amountCents,
    required this.goalCents,
    required this.onEdit,
    this.hidden = false,
    this.compact = false,
  });

  final String label;
  final String caption;
  final int amountCents;
  final int goalCents;
  final VoidCallback onEdit;
  final bool hidden;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hasGoal = goalCents > 0;
    final met = hasGoal && amountCents >= goalCents;
    final color = amountCents > 0
        ? AppColors.income
        : amountCents < 0
        ? AppColors.expense
        : AppColors.muted;
    final gapColor = met
        ? AppColors.income
        : amountCents < 0
        ? AppColors.expense
        : AppColors.muted;
    final gap = goalCents - amountCents;
    final progress = !hasGoal
        ? 0.0
        : (amountCents / goalCents).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: EdgeInsets.all(compact ? 20 : 24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(48, 48),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                child: Text(hasGoal ? '修改目标' : '设置目标'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              hidden ? '••••' : Money.format(amountCents),
              style: AppTheme.numeric(
                size: compact ? 38 : 44,
                color: hidden ? AppColors.ink : color,
                letterSpacing: -1.8,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(caption, style: TextStyle(fontSize: 12, color: AppColors.faint)),
          if (hasGoal && !hidden) ...[
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: progress,
                backgroundColor: AppColors.paperDeep,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              met
                  ? '已经超过目标 ${Money.format(-gap)}'
                  : '离目标还差 ${Money.format(gap)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: gapColor,
              ),
            ),
          ] else if (hasGoal && hidden) ...[
            const SizedBox(height: 12),
            Text(
              '目标 •••• · 差额 ••••',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              '未设置目标',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _AssetsCard extends StatelessWidget {
  const _AssetsCard({
    required this.controller,
    required this.hidden,
    required this.onEdit,
    required this.onEditCategories,
  });

  final LedgerController controller;
  final bool hidden;
  final VoidCallback onEdit;
  final VoidCallback onEditCategories;

  @override
  Widget build(BuildContext context) {
    final total = controller.totalAssetsCents;
    final hasAssets = controller.hasTotalAssets;
    final delta = controller.assetsDeltaCents;
    final lockedPct = controller.lockedAssetPercent;
    final movablePct = 100 - lockedPct;
    final nePct = controller.nonEssentialPercent;
    final categoryNames = expenseCategories
        .map((e) => e.name)
        .where(controller.nonEssentialCategories.contains)
        .toList();
    final categorySummary = categoryNames.isEmpty
        ? '未勾选分类'
        : categoryNames.join('、');

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '总资产与非刚需额度',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              TextButton(
                key: const Key('edit-total-assets'),
                onPressed: onEdit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(48, 40),
                ),
                child: Text(hasAssets ? '核对总资产' : '设置总资产'),
              ),
            ],
          ),
          if (!hasAssets) ...[
            const SizedBox(height: 6),
            Text(
              '设置月初总资产，按 $lockedPct% 不可动、$movablePct% 可动资产的 $nePct% 计算每月非刚需上限。',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ] else ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                hidden ? '••••' : Money.format(total),
                style: AppTheme.numeric(
                  size: 32,
                  color: AppColors.ink,
                  letterSpacing: -1.1,
                ),
              ),
            ),
            if (controller.assetsUpdatedDate.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                delta == 0 || hidden
                    ? '核对于 ${controller.assetsUpdatedDate}'
                    : '核对于 ${controller.assetsUpdatedDate} · 核对后 ${delta > 0 ? '+' : '-'}${Money.format(delta.abs())}',
                style: TextStyle(fontSize: 11.5, color: AppColors.faint),
              ),
            ],
            if (controller.monthlyBaselineMonth.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                hidden
                    ? '${controller.monthlyBaselineMonth} 月初基准 ••••'
                    : '${controller.monthlyBaselineMonth} 月初基准 ${Money.format(controller.monthlyBaselineAssetsCents)}${controller.monthlyBaselineDate.isNotEmpty ? '（锁于 ${controller.monthlyBaselineDate}）' : ''}',
                style: TextStyle(fontSize: 11.5, color: AppColors.faint),
              ),
            ],
            const SizedBox(height: 14),
            _AssetSplitRow(
              label: '不可动资产（月初 $lockedPct% 固定）',
              value: hidden
                  ? '••••'
                  : Money.format(controller.lockedAssetsCents),
            ),
            const Divider(height: 18),
            _AssetSplitRow(
              label: '当前可动资产（实时）',
              value: hidden
                  ? '••••'
                  : Money.format(controller.movableAssetsCents),
              danger: !hidden && controller.isLockedAssetsBreached,
            ),
            if (!hidden && controller.isLockedAssetsBreached) ...[
              const SizedBox(height: 4),
              Text(
                '已触及不可动底线 ${Money.format(controller.lockedAssetsBreachCents)}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.expense,
                ),
              ),
            ],
            const Divider(height: 18),
            _AssetSplitRow(
              label: '本月非刚需上限（月初可动 $nePct%）',
              value: hidden
                  ? '••••'
                  : Money.format(controller.monthlyNonEssentialCapCents),
              highlight: true,
            ),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '非刚需分类：$categorySummary',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('edit-non-essential-categories'),
                  onPressed: onEditCategories,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(44, 36),
                  ),
                  child: const Text('设置'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '不可动资产与非刚需上限按月初基准当月固定，跨月自动刷新；当前可动资产随收支实时变动，便于观察安全余量。',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.faint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AssetSplitRow extends StatelessWidget {
  const _AssetSplitRow({
    required this.label,
    required this.value,
    this.highlight = false,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool highlight;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: highlight ? FontWeight.w600 : FontWeight.w500,
              color: highlight ? AppColors.ink : AppColors.muted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTheme.numeric(
            size: highlight ? 17 : 15,
            weight: (highlight || danger) ? FontWeight.w700 : FontWeight.w600,
            color: danger
                ? AppColors.expense
                : highlight
                ? AppColors.accent
                : AppColors.ink,
          ),
        ),
      ],
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({
    required this.label,
    required this.subtitle,
    required this.cents,
    required this.onTap,
    this.hidden = false,
  });

  final String label;
  final String subtitle;
  final int cents;
  final VoidCallback onTap;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: AppColors.faint),
                  ),
                ],
              ),
            ),
            Text(
              hidden
                  ? '••••'
                  : cents > 0
                  ? Money.format(cents)
                  : '未设置',
              style: AppTheme.numeric(
                size: 16,
                color: (cents > 0 || hidden) ? AppColors.ink : AppColors.faint,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.faint),
          ],
        ),
      ),
    );
  }
}

class _SloganDialog extends StatefulWidget {
  const _SloganDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_SloganDialog> createState() => _SloganDialogState();
}

class _SloganDialogState extends State<_SloganDialog> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('存钱备注'),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: 40,
        textInputAction: TextInputAction.done,
        onSubmitted: (value) => Navigator.of(context).pop(value),
        decoration: const InputDecoration(
          labelText: '备注',
          hintText: '例如：存够钱买手机',
        ),
      ),
      actions: [
        if (widget.initialValue.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).pop(''),
            child: const Text('清除'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_text.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _AmountInputDialog extends StatefulWidget {
  const _AmountInputDialog({
    required this.title,
    required this.labelText,
    required this.hintText,
    required this.initialCents,
    required this.allowZero,
  });

  final String title;
  final String labelText;
  final String hintText;
  final int initialCents;
  final bool allowZero;

  @override
  State<_AmountInputDialog> createState() => _AmountInputDialogState();
}

class _AmountInputDialogState extends State<_AmountInputDialog> {
  late final TextEditingController _text;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(
      text: widget.initialCents > 0 ? Money.inputValue(widget.initialCents) : '',
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _confirm() {
    final raw = _text.text.trim();
    if (raw.isEmpty) {
      Navigator.of(context).pop(0);
      return;
    }
    final cents = Money.tryParseToCents(raw);
    final valid =
        cents != null && (widget.allowZero ? cents >= 0 : cents > 0);
    if (!valid) {
      setState(
        () => _error = widget.allowZero
            ? '请输入 0 到 10 亿元之间的金额（最多两位小数）'
            : '请输入大于 0 且不超过 10 亿元的金额',
      );
      return;
    }
    Navigator.of(context).pop(cents);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _confirm(),
        decoration: InputDecoration(
          prefixText: '¥ ',
          labelText: widget.labelText,
          hintText: widget.hintText,
          errorText: _error,
        ),
      ),
      actions: [
        if (widget.initialCents > 0)
          TextButton(
            onPressed: () => Navigator.of(context).pop(0),
            child: const Text('清除'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('保存')),
      ],
    );
  }
}

class _TotalAssetsDialog extends StatefulWidget {
  const _TotalAssetsDialog({
    required this.initialCents,
    required this.showUpdateBaselineOption,
  });

  final int initialCents;
  final bool showUpdateBaselineOption;

  @override
  State<_TotalAssetsDialog> createState() => _TotalAssetsDialogState();
}

class _TotalAssetsDialogState extends State<_TotalAssetsDialog> {
  late final TextEditingController _text;
  bool _updateBaseline = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(
      text: widget.initialCents > 0 ? Money.inputValue(widget.initialCents) : '',
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _confirm() {
    final raw = _text.text.trim();
    if (raw.isEmpty) {
      Navigator.of(context).pop((cents: 0, updateBaseline: false));
      return;
    }
    final cents = Money.tryParseToCents(raw);
    if (cents == null || cents < 0) {
      setState(() => _error = '请输入 0 到 10 亿元之间的金额（最多两位小数）');
      return;
    }
    Navigator.of(
      context,
    ).pop((cents: cents, updateBaseline: _updateBaseline));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.showUpdateBaselineOption ? '核对总资产' : '设置总资产'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _confirm(),
              decoration: InputDecoration(
                prefixText: '¥ ',
                labelText: '总资产金额',
                hintText: '例如 10000',
                errorText: _error,
              ),
            ),
            if (widget.showUpdateBaselineOption) ...[
              const SizedBox(height: 12),
              CheckboxListTile(
                key: const Key('update-monthly-baseline-checkbox'),
                value: _updateBaseline,
                onChanged: (value) =>
                    setState(() => _updateBaseline = value ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  '同时更新本月月初基准',
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: Text(
                  '不勾选时仅校正当前总资产，保持本月不可动资产与非刚需上限不变',
                  style: TextStyle(fontSize: 11.5, color: AppColors.faint),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.initialCents > 0 || widget.showUpdateBaselineOption)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop((cents: 0, updateBaseline: false)),
            child: const Text('清除'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('保存')),
      ],
    );
  }
}
