import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  String? _category;
  var _account = '微信';
  var _amount = '';
  var _date = DateTime.now();
  final _merchant = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  List<Category> get _categories => _direction == EntryDirection.expense
      ? expenseCategories
      : incomeCategories;

  Color get _accent => AppColors.accent;

  bool get _validAmount => (Money.tryParseToCents(_amount) ?? 0) > 0;

  @override
  void dispose() {
    _merchant.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setDirection(EntryDirection direction) {
    setState(() {
      _direction = direction;
      _category = null;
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
    final firstDate = DateTime(2000);
    final lastDate = DateTime(2100, 12, 31);
    final initialDate = _date.isBefore(firstDate)
        ? firstDate
        : (_date.isAfter(lastDate) ? lastDate : _date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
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
    if (_saving) return;
    final cents = Money.tryParseToCents(_amount);
    if (cents == null || cents <= 0) {
      setState(() => _step = 1);
      return;
    }
    _saving = true;
    widget.controller.addManual(
      occurredAt: _date,
      direction: _direction,
      amountCents: cents,
      category: _category!,
      account: _account,
      merchant: _merchant.text,
      note: _note.text,
    );
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: (node, event) {
        if (_step != 1 || event is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.backspace) {
          _backspace();
        } else if (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) {
          if (_validAmount) _amountNext();
        } else if (event.character != null &&
            RegExp(r'^[0-9.]$').hasMatch(event.character!)) {
          _append(event.character!);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      autofocus: true,
      child: Column(
        children: [
          _StepBar(
            step: _step,
            onBack: _step == 0 ? null : () => setState(() => _step--),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: switch (_step) {
                0 => _buildCategory(),
                1 => _buildAmount(),
                _ => _buildDetails(),
              },
            ),
          ),
          if (_step > 0)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (!_validAmount || _saving)
                        ? null
                        : _step == 1
                        ? _amountNext
                        : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(
                      _step == 1
                          ? '确定金额'
                          : '保存${_direction.label} ${Money.format(Money.tryParseToCents(_amount) ?? 0)}',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCategory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DirectionPicker(value: _direction, onChanged: _setDirection),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final scaler = MediaQuery.textScalerOf(context);
            var widest = 0.0;
            for (final category in _categories) {
              final painter = TextPainter(
                text: TextSpan(
                  text: category.name,
                  style: const TextStyle(fontSize: 13),
                ),
                textDirection: Directionality.of(context),
                textScaler: scaler,
              )..layout();
              if (painter.width > widest) widest = painter.width;
            }
            final fourWidth = (constraints.maxWidth - 24) / 4;
            final columns = scaler.scale(13) > 17 || fourWidth < widest + 16
                ? 3
                : 4;
            final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in _categories)
                  SizedBox(
                    width: width,
                    child: _CategoryButton(
                      category: category,
                      selected: _category == category.name,
                      onTap: () => setState(() {
                        _category = category.name;
                        _step = 1;
                      }),
                    ),
                  ),
              ],
            );
          },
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
          category: _category!,
          accent: _accent,
        ),
        const SizedBox(height: 24),
        Text(
          '金额',
          style: TextStyle(
            fontSize: 12,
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
                style: AppTheme.numeric(size: 40, color: _accent),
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
          category: _category!,
          accent: _accent,
          amountCents: cents,
        ),
        const SizedBox(height: 18),
        Text(
          '账户',
          style: TextStyle(
            fontSize: 12,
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
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.input,
              borderRadius: BorderRadius.circular(8),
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
                Expanded(
                  child: Text(
                    '${fullDayLabel(_date)}  ${timeLabel(_date)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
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
            width: 48,
            child: onBack == null
                ? null
                : IconButton(
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    tooltip: '返回上一步',
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
          ),
          Expanded(
            child: Text(
              ['分类 · 1/3', '金额 · 2/3', '补充 · 3/3'][step],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          for (final direction in EntryDirection.values)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(direction),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: value == direction
                        ? AppColors.card
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    direction.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: value == direction
                          ? AppColors.accent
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

class _CategoryButton extends StatefulWidget {
  const _CategoryButton({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryButton> createState() => _CategoryButtonState();
}

class _CategoryButtonState extends State<_CategoryButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final category = widget.category;
    return Semantics(
      selected: selected,
      button: true,
      label: category.name,
      child: Material(
        color: selected ? AppColors.accentSoft : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: _focused ? AppColors.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.accent.withValues(alpha: 0.06),
          focusColor: AppColors.accent.withValues(alpha: 0.16),
          highlightColor: AppColors.accent.withValues(alpha: 0.12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selected ? Icons.check_rounded : category.icon,
                    size: 22,
                    color: selected ? AppColors.accent : AppColors.ink,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    category.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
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
    return GridView(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 48,
      ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final key in keys)
          _KeyButton(
            label: key,
            onTap: key == '.' ? onDot : () => onDigit(key),
          ),
        _KeyButton(
          label: '删除',
          icon: Icons.backspace_outlined,
          onTap: onBackspace,
        ),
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
      borderRadius: BorderRadius.circular(8),
      child: Ink(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.line),
        ),
        child: Center(
          child: icon != null
              ? Semantics(
                  label: '删除一位',
                  child: Icon(icon, size: 20, color: AppColors.muted),
                )
              : Text(
                  label!,
                  style: AppTheme.numeric(size: 22, color: AppColors.ink),
                ),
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
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : AppColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? accent : AppColors.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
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
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            direction.label,
            style: TextStyle(
              fontSize: 12,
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
