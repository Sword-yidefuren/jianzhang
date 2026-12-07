import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import 'import_page.dart';
import '../sheets/entry_sheet.dart';
import '../theme.dart';
import '../widgets/components.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.onOpenSavings,
  });

  final LedgerController controller;
  final VoidCallback onOpenSavings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TextEditingController _searchController;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.controller.search);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      widget.controller.setSearch(value.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    widget.controller.setSearch('');
    setState(() {});
  }

  Future<void> _openImport() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ImportPage(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final groups = _groupEntries(controller.monthEntries);
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 20.0 : 36.0;

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: EdgeInsets.fromLTRB(horizontal, 26, horizontal, 96),
            children: [
              PageHeader(
                kicker: 'Jianzhang',
                title: '记账',
                trailing: TextButton.icon(
                  onPressed: _openImport,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('导入'),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  MonthSwitcher(
                    month: controller.selectedMonth,
                    current: controller.isCurrentMonth,
                    onPrevious: () => controller.shiftMonth(-1),
                    onNext: () => controller.shiftMonth(1),
                    onCurrent: () => controller.goToMonth(DateTime.now()),
                  ),
                  Text(
                    '${controller.summary.count} 笔',
                    style: TextStyle(fontSize: 14, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 24),
              _SummaryCard(
                controller: controller,
                onOpenSavings: widget.onOpenSavings,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索账目或日期',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChip(
                    label: '全部',
                    selected: controller.filter == null,
                    onTap: () => controller.setFilter(null),
                  ),
                  _FilterChip(
                    label: '支出',
                    selected: controller.filter == EntryDirection.expense,
                    onTap: () => controller.setFilter(EntryDirection.expense),
                  ),
                  _FilterChip(
                    label: '收入',
                    selected: controller.filter == EntryDirection.income,
                    onTap: () => controller.setFilter(EntryDirection.income),
                  ),
                  if (controller.search.isNotEmpty || controller.filter != null)
                    TextButton(
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        controller.clearFilters();
                        setState(() {});
                      },
                      child: const Text('清空筛选'),
                    ),
                  if (controller.search.isNotEmpty || controller.filter != null)
                    Text(
                      '${controller.monthEntries.length} 笔',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (groups.isEmpty)
                EmptyState(
                  compact: true,
                  icon: Icons.receipt_long_rounded,
                  title:
                      controller.search.isNotEmpty || controller.filter != null
                      ? '没有匹配的账目'
                      : '这个月还没有账目',
                  message:
                      controller.search.isNotEmpty || controller.filter != null
                      ? '换个关键词，或清空筛选。'
                      : '点「记一笔」，或导入账单。',
                  action: OutlinedButton.icon(
                    onPressed: _openImport,
                    icon: const Icon(Icons.file_download_outlined, size: 18),
                    label: const Text('导入账单'),
                  ),
                )
              else
                for (final group in groups)
                  _DayGroupCard(group: group, controller: controller),
            ],
          ),
        ),
      ),
    );
  }

  List<_DayGroup> _groupEntries(List<LedgerEntry> entries) {
    final groups = <_DayGroup>[];
    for (final entry in entries) {
      final day = dateOnly(entry.occurredAt);
      if (groups.isEmpty || !isSameDay(groups.last.date, day)) {
        groups.add(_DayGroup(date: day, entries: [entry]));
      } else {
        groups.last.entries.add(entry);
      }
    }
    return groups;
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.controller, required this.onOpenSavings});

  final LedgerController controller;
  final VoidCallback onOpenSavings;

  @override
  Widget build(BuildContext context) {
    final summary = controller.summary;
    final period = controller.isCurrentMonth ? '本月' : '当月';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$period支出',
          style: TextStyle(fontSize: 14, color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        Text(
          Money.format(summary.expenseCents),
          style: AppTheme.numeric(size: 44, letterSpacing: -1.4),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 24,
          runSpacing: 16,
          children: [
            _HeroMetric(
              label: '收入',
              value: Money.format(summary.incomeCents),
              color: summary.incomeCents > 0 ? AppColors.income : AppColors.ink,
            ),
            _HeroMetric(
              label: '日均支出',
              value: Money.format(_dailyAverage(summary, controller)),
            ),
          ],
        ),
        if (summary.expenseCents > 0 &&
            controller.expenseCategoryTotals.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '${controller.expenseCategoryTotals.first.category}占支出 '
            '${(controller.expenseCategoryTotals.first.amountCents / summary.expenseCents * 100).round()}%',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
        const SizedBox(height: 20),
        if (controller.isCurrentMonth)
          _SavingsLine(controller: controller, onTap: onOpenSavings)
        else
          _BalanceLine(netCents: summary.netCents, period: period),
      ],
    );
  }

  int _dailyAverage(LedgerSummary summary, LedgerController controller) {
    final month = controller.selectedMonth;
    final now = DateTime.now();
    final days = isSameMonth(month, now) ? now.day : daysInMonth(month);
    return days <= 0 ? 0 : (summary.expenseCents / days).round();
  }
}

class _BalanceLine extends StatelessWidget {
  const _BalanceLine({required this.netCents, this.period = '本月'});

  final int netCents;
  final String period;

  @override
  Widget build(BuildContext context) {
    final negative = netCents < 0;
    final color = negative
        ? AppColors.expense
        : netCents > 0
        ? AppColors.income
        : AppColors.ink;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (negative) ...[
          Icon(Icons.error_outline_rounded, size: 20, color: color),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            '$period${negative ? '超支' : '结余'} ${Money.format(netCents.abs())}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _SavingsLine extends StatelessWidget {
  const _SavingsLine({required this.controller, required this.onTap});

  final LedgerController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final goal = controller.monthGoalCents;
    final net = controller.summary.netCents;
    final gap = goal - net;
    final progress = goal > 0 ? (net / goal).clamp(0.0, 1.0).toDouble() : 0.0;
    return Material(
      color: AppColors.paperDeep,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BalanceLine(netCents: net),
              const SizedBox(height: 8),
              Text(
                goal <= 0
                    ? '设置存钱目标 →'
                    : '目标 ${Money.format(goal)} · '
                          '${gap > 0 ? '还差' : '超出'} ${Money.format(gap.abs())}',
                style: TextStyle(fontSize: 14, color: AppColors.muted),
              ),
              if (goal > 0) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  minHeight: 4,
                  value: progress,
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: AppColors.line,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.income),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: TextStyle(color: AppColors.muted),
          ),
          TextSpan(
            text: value,
            style: AppTheme.numeric(
              size: 16,
              weight: FontWeight.w500,
              color: color,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
      style: TextStyle(fontSize: 14, color: AppColors.ink, height: 1.5),
    );
  }
}

class _DayGroup {
  _DayGroup({required this.date, required this.entries});

  final DateTime date;
  final List<LedgerEntry> entries;

  int get netCents => entries.fold(
    0,
    (sum, entry) =>
        sum +
        (entry.direction == EntryDirection.income
            ? entry.amountCents
            : -entry.amountCents),
  );
}

class _DayGroupCard extends StatelessWidget {
  const _DayGroupCard({required this.group, required this.controller});

  final _DayGroup group;
  final LedgerController controller;

  @override
  Widget build(BuildContext context) {
    final net = group.netCents;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                dayLabel(group.date),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              Text(
                '${group.entries.length} 笔 · ${net >= 0 ? '+' : '−'}${Money.format(net.abs())}',
                style: AppTheme.numeric(
                  size: 12,
                  weight: FontWeight.w500,
                  color: net > 0 ? AppColors.income : AppColors.muted,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final entry in group.entries) ...[
            Dismissible(
              key: ValueKey('entry-${entry.id}'),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 18),
                decoration: BoxDecoration(
                  color: AppColors.paperDeep,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.ink,
                  size: 22,
                ),
              ),
              confirmDismiss: (_) => showConfirmDialog(
                context,
                title: '删除这笔账？',
                message: '删除后无法恢复，统计会立即更新。',
                confirmLabel: '删除',
                destructive: true,
              ),
              onDismissed: (_) => controller.deleteEntry(entry.id!),
              child: EntryTile(
                entry: entry,
                onTap: () => showEntryEditor(context, controller, entry: entry),
              ),
            ),
            const Divider(height: 1, indent: 44),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: selected ? AppColors.accentSoft : Colors.transparent,
            border: Border.all(
              color: selected ? AppColors.accent : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppColors.accent : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}
