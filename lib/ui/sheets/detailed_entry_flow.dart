import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';

class DetailedEntryFlow extends StatefulWidget {
  const DetailedEntryFlow({
    super.key,
    required this.controller,
    required this.onSaved,
  });

  final LedgerController controller;
  final VoidCallback onSaved;

  @override
  State<DetailedEntryFlow> createState() => _DetailedEntryFlowState();
}

class _DetailedEntryFlowState extends State<DetailedEntryFlow> {
  static const _accounts = ['微信', '支付宝', '银行卡', '现金', '其他'];

  var _step = 0;
  var _direction = EntryDirection.expense;
  var _category = '餐饮';
  var _account = '微信';
  var _amount = '';
  var _date = DateTime.now();
  final _merchant = TextEditingController();
  final _note = TextEditingController();

  List<Category> get _categories => _direction == EntryDirection.expense
      ? expenseCategories
      : incomeCategories;

  Color get _accent => _direction == EntryDirection.expense
      ? AppColors.expense
      : AppColors.income;

  @override
  void dispose() {
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setDirection(EntryDirection direction) {
    setState(() {
      _direction = direction;
      _category =
          (direction == EntryDirection.expense
                  ? expenseCategories
                  : incomeCategories)
              .first
              .name;
    });
  }

  void _append(String value) {
    setState(() {
      if (value == '.') {
        if (_amount.contains('.')) return;
        _amount = _amount.isEmpty ? '0.' : '$_amount.';
        return;
      }
      if (_amount.contains('.')) {
        final decimals = _amount.split('.').last.length;
        if (decimals >= 2) return;
      }
      if (_amount == '0') _amount = '';
      if (_amount.replaceAll('.', '').length >= 9) return;
      _amount += value;
    });
  }

  void _backspace() {
    if (_amount.isEmpty) return;
    setState(() => _amount = _amount.substring(0, _amount.length - 1));
  }

  void _amountNext() {
    final cents = Money.tryParseToCents(_amount);
    if (cents == null || cents <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('先输入金额')));
      return;
    }
    setState(() => _step = 2);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      );
    });
  }

  void _save() {
    final cents = Money.tryParseToCents(_amount);
    if (cents == null || cents <= 0) {
      setState(() => _step = 1);
      return;
    }
    widget.controller.addManual(
      occurredAt: _date,
      direction: _direction,
      amountCents: cents,
      category: _category,
      account: _account,
      merchant: _merchant.text,
      note: _note.text,
    );
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 4),
        _StepBar(
          step: _step,
          onBack: _step == 0
              ? null
              : () {
                  setState(() => _step--);
                },
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: switch (_step) {
              0 => _buildCategory(),
              1 => _buildAmount(),
              _ => _buildDetails(),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCategory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DirectionPicker(value: _direction, onChanged: _setDirection),
        const SizedBox(height: 20),
        const Text(
          '选一个分类',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in _categories)
              _CategoryButton(
                category: category,
                selected: _category == category.name,
                onTap: () {
                  setState(() {
                    _category = category.name;
                    _step = 1;
                  });
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildAmount() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SummaryLine(
          direction: _direction,
          category: _category,
          accent: _accent,
        ),
        const SizedBox(height: 24),
        Text(
          '金额',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.2,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('¥', style: AppTheme.numeric(size: 30, color: _accent)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _amount.isEmpty ? '0' : _amount,
                style: AppTheme.numeric(size: 48, color: _accent),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _Keypad(
          onDigit: _append,
          onDot: () => _append('.'),
          onBackspace: _backspace,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _amountNext,
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: const Text('确定'),
          ),
        ),
      ],
    );
  }

  Widget _buildDetails() {
    final cents = Money.tryParseToCents(_amount) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SummaryLine(
          direction: _direction,
          category: _category,
          accent: _accent,
          amountCents: cents,
        ),
        const SizedBox(height: 18),
        Text(
          '账户',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.2,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final account in _accounts)
              _ChoicePill(
                label: account,
                selected: _account == account,
                accent: _accent,
                onTap: () => setState(() => _account = account),
              ),
          ],
        ),
        const SizedBox(height: 18),
        InkWell(
          onTap: _pickDate,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.input,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 10),
                Text(
                  '${fullDayLabel(_date)}  ${timeLabel(_date)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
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
        TextField(
          controller: _merchant,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: '商家 / 用途',
            hintText: '例如：午饭、滴滴、房租',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLines: 2,
          minLines: 1,
          decoration: const InputDecoration(
            labelText: '备注（可选）',
            hintText: '补充一点信息',
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text('保存 ${_direction.label}'),
          ),
        ),
      ],
    );
  }
}

class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.onBack});

  final int step;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: onBack == null
                ? null
                : IconButton(
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
          ),
          Expanded(
            child: Text(
              ['选择分类', '输入金额', '补充信息'][step],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '${step + 1}/3',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 10.5, color: AppColors.faint),
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionPicker extends StatelessWidget {
  const _DirectionPicker({required this.value, required this.onChanged});

  final EntryDirection value;
  final ValueChanged<EntryDirection> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          for (final direction in EntryDirection.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(direction),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: value == direction
                        ? AppColors.card
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    direction.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: value == direction
                          ? (direction == EntryDirection.expense
                                ? AppColors.expense
                                : AppColors.income)
                          : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? category.color.withValues(alpha: 0.16)
                : AppColors.card,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? category.color : AppColors.line,
            ),
          ),
          child: Column(
            children: [
              Icon(category.icon, size: 20, color: category.color),
              const SizedBox(height: 5),
              Text(
                category.name,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onDot,
    required this.onBackspace,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDot;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0'];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.1,
      children: [
        for (final key in keys)
          _KeyButton(
            label: key,
            onTap: key == '.' ? onDot : () => onDigit(key),
          ),
        _KeyButton(icon: Icons.backspace_outlined, onTap: onBackspace),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({this.label, this.icon, required this.onTap});

  final String? label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: label == null ? null : ValueKey('key-$label'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: icon != null
            ? Icon(icon, size: 20, color: AppColors.muted)
            : Text(
                label!,
                style: AppTheme.numeric(size: 22, color: AppColors.ink),
              ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : AppColors.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: selected ? accent : AppColors.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? accent : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.direction,
    required this.category,
    required this.accent,
    this.amountCents,
  });

  final EntryDirection direction;
  final String category;
  final Color accent;
  final int? amountCents;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            direction.label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          category,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        if (amountCents != null) ...[
          const Spacer(),
          Text(
            Money.format(amountCents!),
            style: AppTheme.numeric(size: 18, color: accent),
          ),
        ],
      ],
    );
  }
}
