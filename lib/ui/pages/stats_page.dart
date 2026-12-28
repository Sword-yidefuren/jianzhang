import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../data/ledger_store.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/category_chart.dart';
import '../widgets/components.dart';
import '../widgets/trend_chart.dart';

class _StatsSnapshot {
  const _StatsSnapshot({
    required this.summary,
    required this.totals,
    required this.extremes,
    required this.trend,
    required this.totalCents,
    required this.entryCount,
  });

  final LedgerSummary summary;
  final List<CategoryTotal> totals;
  final PeriodExtremes extremes;
  final List<MonthTotal> trend;
  final int totalCents;
  final int entryCount;
}

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  EntryDirection _direction = EntryDirection.expense;
  bool _yearView = false;
  int _year = DateTime.now().year;

  (int, bool, int, EntryDirection, DateTime)? _cacheKey;
  _StatsSnapshot? _snapshot;

  _StatsSnapshot _resolveSnapshot(LedgerController controller) {
    final key = (
      controller.revision,
      _yearView,
      _year,
      _direction,
      controller.selectedMonth,
    );
    final cached = _snapshot;
    if (cached != null && _cacheKey == key) return cached;

    final summary = _yearView
        ? controller.store.summaryForYear(_year)
        : controller.summary;
    final totals = _yearView
        ? controller.store.categoryTotalsForYear(_year, _direction)
        : controller.categoryTotalsFor(_direction);
    final extremes = _yearView
        ? controller.store.periodExtremesForYear(_year, _direction)
        : controller.store.periodExtremesForMonth(
            controller.selectedMonth,
            _direction,
          );
    final trend = _yearView
        ? controller.store.monthlyTotalsForYear(_year)
        : controller.trend;
    final totalCents = _direction == EntryDirection.expense
        ? summary.expenseCents
        : summary.incomeCents;
    final entryCount = totals.fold<int>(0, (sum, item) => sum + item.count);

    final snapshot = _StatsSnapshot(
      summary: summary,
      totals: totals,
      extremes: extremes,
      trend: trend,
      totalCents: totalCents,
      entryCount: entryCount,
    );
    _cacheKey = key;
    _snapshot = snapshot;
    return snapshot;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final snapshot = _resolveSnapshot(controller);
    final summary = snapshot.summary;
    final totalCents = snapshot.totalCents;
    final entryCount = snapshot.entryCount;
    final extremes = snapshot.extremes;
    final totals = snapshot.totals;
    final trend = snapshot.trend;
    final days = _yearView
        ? _yearDays
        : (controller.isCurrentMonth
              ? DateTime.now().day
              : daysInMonth(controller.selectedMonth));
    final dailyAverage = days <= 0 ? 0 : (totalCents / days).round();
    final bool hidden = controller.amountsHidden;
    final periodLabel = _yearView
        ? '$_year年'
        : monthLabel(controller.selectedMonth);

    return PageScrollBody(
      children: [
        PageHeader(title: '统计'),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _RangeToggle(
              yearView: _yearView,
              onChanged: (value) => setState(() {
                _yearView = value;
                if (value) _year = controller.selectedMonth.year;
              }),
            ),
            _StatsToggle(
              value: _direction,
              onChanged: (value) => setState(() => _direction = value),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_yearView)
              _YearSwitcher(
                year: _year,
                onPrevious: () => setState(() => _year--),
                onNext: () => setState(() => _year++),
              )
            else
              MonthSwitcher(
                month: controller.selectedMonth,
                current: controller.isCurrentMonth,
                onPrevious: () => controller.shiftMonth(-1),
                onNext: () => controller.shiftMonth(1),
                onCurrent: () => controller.goToMonth(DateTime.now()),
              ),
            Text(
              '$entryCount 笔',
              style: TextStyle(fontSize: 11, color: AppColors.faint),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _yearView
                              ? '$_year年${_direction.label}'
                              : '${controller.isCurrentMonth ? '本月' : '当月'}${_direction.label}',
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                        child: Text(
                          hidden ? '••••' : Money.format(totalCents),
                          style: AppTheme.numeric(
                            size: 38,
                            color: AppColors.accent,
                          ),
                        ),
                        ),
                      ],
                    ),
                  ),
                  SoftTag(
                    label: '$entryCount 笔',
                    color: AppColors.muted,
                    background: AppColors.paperDeep,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: MetricCell(
                      label: '日均',
                      value: hidden ? '••••' : Money.format(dailyAverage),
                    ),
                  ),
                  Expanded(
                    child: MetricCell(
                      label: '最大单笔',
                      value: extremes.biggestCents == null
                          ? '—'
                          : hidden
                          ? '••••'
                          : Money.format(extremes.biggestCents!),
                    ),
                  ),
                  Expanded(
                    child: MetricCell(
                      label: '记账天数',
                      value: '${extremes.activeDays} 天',
                      align: CrossAxisAlignment.end,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _yearView ? '全年趋势' : '近 6 个月',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _direction == EntryDirection.expense ? '支出趋势' : '收入趋势',
                    style: TextStyle(fontSize: 10.5, color: AppColors.faint),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TrendChart(
                data: trend,
                direction: _direction,
                hideAmount: hidden,
                selectedMonth: _yearView
                    ? DateTime(
                        _year,
                        _year == DateTime.now().year
                            ? DateTime.now().month
                            : 12,
                      )
                    : controller.selectedMonth,
                onMonthTap: (month) {
                  controller.goToMonth(month);
                  setState(() => _yearView = false);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _yearView
                        ? '$_year年${_direction.label}分类'
                        : '${_direction.label}分类',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '占 ${_direction.label}比例',
                    style: TextStyle(fontSize: 10.5, color: AppColors.faint),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              CategoryBreakdown(
                totals: totals,
                totalCents: _direction == EntryDirection.expense
                    ? summary.expenseCents
                    : summary.incomeCents,
                direction: _direction,
                hideAmount: hidden,
                maxRows: 8,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            '$periodLabel · 共 ${summary.count} 笔账',
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.faint,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }

  int get _yearDays {
    final now = DateTime.now();
    final start = DateTime.utc(_year);
    if (_year == now.year) {
      return DateTime.utc(now.year, now.month, now.day)
              .difference(start)
              .inDays +
          1;
    }
    return DateTime.utc(_year + 1).difference(start).inDays;
  }
}

class _RangeToggle extends StatelessWidget {
  const _RangeToggle({required this.yearView, required this.onChanged});

  final bool yearView;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _RangeItem(
            label: '月',
            selected: !yearView,
            onTap: () => onChanged(false),
          ),
          _RangeItem(
            label: '年',
            selected: yearView,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _RangeItem extends StatelessWidget {
  const _RangeItem({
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.card : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.ink : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _YearSwitcher extends StatelessWidget {
  const _YearSwitcher({
    required this.year,
    required this.onPrevious,
    required this.onNext,
  });

  final int year;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _YearArrow(icon: Icons.chevron_left_rounded, onTap: onPrevious),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '$year年',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _YearArrow(icon: Icons.chevron_right_rounded, onTap: onNext),
        ],
      ),
    );
  }
}

class _YearArrow extends StatelessWidget {
  const _YearArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Icon(icon, size: 18, color: AppColors.muted),
      ),
    );
  }
}

class _StatsToggle extends StatelessWidget {
  const _StatsToggle({required this.value, required this.onChanged});

  final EntryDirection value;
  final ValueChanged<EntryDirection> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final direction in EntryDirection.values)
            InkWell(
              onTap: () => onChanged(direction),
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: value == direction
                      ? AppColors.card
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  direction.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: value == direction
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: value == direction
                        ? AppColors.accent
                        : AppColors.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
