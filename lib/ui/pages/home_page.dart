import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../data/recurring_bill.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../sheets/assistant_sheet.dart';
import '../sheets/day_detail_sheet.dart';
import '../sheets/quick_record_sheet.dart';
import '../sheets/recurring_bill_sheet.dart';
import '../theme.dart';
import '../widgets/crane_fab.dart';
import '../widgets/inline_calendar.dart';
import '../widgets/privacy_unlock.dart';
import '../widgets/seal_stamp.dart';
import '../widgets/timeline_ruler.dart';
import 'month_ledger_page.dart';
import 'recurring_bills_page.dart';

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
  bool _calendarOpen = false;

  Future<void> _togglePrivacy() async {
    final controller = widget.controller;
    if (!controller.amountsHidden) {
      controller.setAmountsHidden(true);
      return;
    }
    await requestUnlockAmounts(context, controller);
  }

  void _openMonthLedger() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => MonthLedgerPage(controller: widget.controller),
      ),
    );
  }

  void _openRecurringBills() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            RecurringBillsPage(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final selectedDay = controller.selectedDay;
    final today = dateOnly(DateTime.now());
    final dayEntries = controller.entriesForDay(selectedDay);
    final dayPlans = controller.plannedBillsForDay(selectedDay, today: today);
    final nextPlan = controller.nextPlannedBill(today: today);
    final monthUnresolvedCount = controller
        .plannedBillsForMonth(controller.selectedMonth, today: today)
        .where((p) => p.isUnresolved)
        .length;
    final hidden = controller.amountsHidden;
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 18.0 : 32.0;

    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 120),
                children: [
              // 顶部 B2 素纸时间轴区（淡横格纸底 + 中式朱砂闲章）
              Container(
                decoration: BoxDecoration(
                  color: AppColors.paper,
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: CustomPaint(
                  painter: _RuledPaperPainter(lineColor: AppColors.line),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 52,
                        right: horizontal - 2,
                        child: ChineseSealStamp(month: selectedDay.month),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _TopBar(
                            selectedDay: selectedDay,
                            calendarOpen: _calendarOpen,
                            isToday: controller.isSelectedToday,
                            amountsHidden: hidden,
                            horizontalPadding: horizontal,
                            onToggleCalendar: () =>
                                setState(() => _calendarOpen = !_calendarOpen),
                            onGoToday: () {
                              setState(() => _calendarOpen = false);
                              controller.selectDay(today);
                            },
                            onTogglePrivacy: _togglePrivacy,
                          ),
                          _DaySpotlight(
                            day: selectedDay,
                            today: today,
                            entries: dayEntries,
                            plannedBills: dayPlans,
                            hidden: hidden,
                            horizontalPadding: horizontal,
                            onTapSummary: () {
                              final hasPlans = dayPlans.isNotEmpty;
                              final isFuture = selectedDay.isAfter(today);
                              if (dayEntries.isNotEmpty || hasPlans) {
                                showDayDetailSheet(context, controller);
                              } else if (isFuture) {
                                showRecurringBillSheet(
                                  context,
                                  controller,
                                  initialDate: selectedDay,
                                );
                              } else {
                                showQuickRecordSheet(context, controller);
                              }
                            },
                          ),
                          TimelineRuler(
                            selectedDay: selectedDay,
                            today: today,
                            activeDaysForMonth: controller.activeDaysInMonth,
                            dayMarkerFor: controller.dayMarkerFor,
                            onSelectDay: controller.selectDay,
                            onTapActiveDay: () {
                              final hasPlans = dayPlans.isNotEmpty;
                              final isFuture = selectedDay.isAfter(today);
                              if (dayEntries.isNotEmpty || hasPlans) {
                                showDayDetailSheet(context, controller);
                              } else if (isFuture) {
                                showRecurringBillSheet(
                                  context,
                                  controller,
                                  initialDate: selectedDay,
                                );
                              } else {
                                showQuickRecordSheet(context, controller);
                              }
                            },
                          ),
                          if (_calendarOpen)
                            InlineMonthCalendar(
                              selectedDay: selectedDay,
                              today: today,
                              activeDaysForMonth: controller.activeDaysInMonth,
                              dayMarkerFor: controller.dayMarkerFor,
                              onPickDay: (day) {
                                setState(() => _calendarOpen = false);
                                controller.selectDay(day);
                              },
                              onCollapse: () =>
                                  setState(() => _calendarOpen = false),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              // 月度概览（完整保留原首页全部字段）
              Padding(
                padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 0),
                child: _SummaryCard(
                  controller: controller,
                  hidden: hidden,
                  onOpenSavings: widget.onOpenSavings,
                  onOpenRecurring: _openRecurringBills,
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: const Divider(height: 1),
              ),
              // 快捷区：下一笔待扣 + 整月流水（替代原首页常驻逐日明细）
              Padding(
                padding: EdgeInsets.fromLTRB(horizontal, 4, horizontal, 0),
                child: _ShortcutRow(
                  key: const Key('b2-next-planned-row'),
                  icon: Icons.event_repeat_rounded,
                  title: nextPlan == null
                      ? '周期与待扣计划'
                      : '${nextPlan.isOverdue ? '待确认' : '下一笔待扣'} · ${nextPlan.dueDate.month}月${nextPlan.dueDate.day}日 ${nextPlan.rule.title}',
                  subtitle: nextPlan == null
                      ? '管理续费、年费与未来开销'
                      : '${nextPlan.rule.frequency.label} · ${controller.selectedMonth.month}月待扣 $monthUnresolvedCount 笔',
                  tailLabel: nextPlan == null
                      ? '添加'
                      : (hidden ? '••••' : Money.format(nextPlan.rule.amountCents)),
                  onTap: _openRecurringBills,
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: const Divider(height: 1, indent: 46),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 12),
                child: _ShortcutRow(
                  key: const Key('b2-month-ledger-row'),
                  icon: Icons.receipt_long_rounded,
                  title: '整月流水 · ${controller.allMonthEntries.length} 笔',
                  subtitle: '${controller.selectedMonth.month}月完整账目与筛选',
                  tailLabel: '查看',
                  onTap: _openMonthLedger,
                ),
              ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 36,
            bottom: 56,
            child: PaperCraneFab(
              key: const Key('b2-assistant-fab'),
              iconId: controller.assistantIconId,
              onTap: () => showAssistantSheet(context, controller),
            ),
          ),
        ],
      ),
    );
  }
}

class _RuledPaperPainter extends CustomPainter {
  const _RuledPaperPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: AppColors.isDark ? 0.5 : 0.72)
      ..strokeWidth = 1;
    for (double y = 27.5; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RuledPaperPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.selectedDay,
    required this.calendarOpen,
    required this.isToday,
    required this.amountsHidden,
    required this.horizontalPadding,
    required this.onToggleCalendar,
    required this.onGoToday,
    required this.onTogglePrivacy,
  });

  final DateTime selectedDay;
  final bool calendarOpen;
  final bool isToday;
  final bool amountsHidden;
  final double horizontalPadding;
  final VoidCallback onToggleCalendar;
  final VoidCallback onGoToday;
  final VoidCallback onTogglePrivacy;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final height = (50 * scaler.scale(14) / 14).clamp(50.0, 68.0);
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(left: horizontalPadding, right: horizontalPadding - 6),
        child: Row(
          children: [
            Flexible(
              child: InkWell(
                key: const Key('b2-month-toggle'),
                onTap: onToggleCalendar,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          monthLabel(selectedDay),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        calendarOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: AppColors.ink,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            if (!isToday) ...[
              InkWell(
                key: const Key('b2-today-pill'),
                onTap: onGoToday,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.accent),
                  ),
                  child: Text(
                    '今天',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            IconButton(
              key: const Key('b2-privacy-toggle'),
              tooltip: amountsHidden ? '显示金额' : '隐藏金额',
              visualDensity: VisualDensity.compact,
              onPressed: onTogglePrivacy,
              icon: Icon(
                amountsHidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DaySpotlight extends StatelessWidget {
  const _DaySpotlight({
    required this.day,
    required this.today,
    required this.entries,
    required this.plannedBills,
    required this.hidden,
    required this.horizontalPadding,
    required this.onTapSummary,
  });

  final DateTime day;
  final DateTime today;
  final List<LedgerEntry> entries;
  final List<PlannedBillInstance> plannedBills;
  final bool hidden;
  final double horizontalPadding;
  final VoidCallback onTapSummary;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final scale = (scaler.scale(14) / 14).clamp(1.0, 1.8);
    final isToday = isSameDay(day, today);
    final isFuture = day.isAfter(today);
    final expenseCents = entries
        .where((e) => e.direction == EntryDirection.expense)
        .fold<int>(0, (sum, e) => sum + e.amountCents);
    final incomeCents = entries
        .where((e) => e.direction == EntryDirection.income)
        .fold<int>(0, (sum, e) => sum + e.amountCents);
    final unresolvedPlans = plannedBills.where((p) => p.isUnresolved).toList();
    final pendingCents = unresolvedPlans.fold<int>(
      0,
      (sum, p) => sum + p.rule.amountCents,
    );

    final isEmpty = entries.isEmpty;
    final hasUnresolved = unresolvedPlans.isNotEmpty;
    final showFuturePending = isEmpty && isFuture && hasUnresolved;

    final mainText = hidden
        ? (showFuturePending ? '待扣 ••••' : '••••')
        : showFuturePending
        ? '待扣 ${Money.format(pendingCents)}'
        : (isEmpty && isFuture)
        ? '—'
        : Money.format(expenseCents);
    final rightLabel = showFuturePending
        ? '待扣计划'
        : (isFuture && isEmpty ? '未来日期' : '收入');
    final incomeText = hidden
        ? '••••'
        : incomeCents > 0
        ? Money.format(incomeCents)
        : '—';

    final String summaryText;
    final String summaryAction;
    final bool useAccentSummary;
    if (!isEmpty) {
      final preview = entries.take(2).map((e) => e.title).join('、');
      final base = entries.length > 2
          ? '$preview等 ${entries.length} 笔'
          : '$preview ${entries.length} 笔';
      summaryText = hasUnresolved
          ? '$base · 待扣 ${unresolvedPlans.length} 项'
          : base;
      summaryAction = '查看明细';
      useAccentSummary = true;
    } else if (showFuturePending) {
      final names = unresolvedPlans.take(2).map((p) => p.rule.title).join('、');
      summaryText = unresolvedPlans.length > 2
          ? '$names等 ${unresolvedPlans.length} 项 · 待扣'
          : '$names · 待扣';
      summaryAction = '查看计划';
      useAccentSummary = true;
    } else if (hasUnresolved) {
      final first = unresolvedPlans.first;
      final tag = first.isOverdue ? '待确认' : '今日待扣';
      summaryText = unresolvedPlans.length > 1
          ? '${first.rule.title}等 ${unresolvedPlans.length} 项 · $tag'
          : '${first.rule.title} · $tag';
      summaryAction = '去处理';
      useAccentSummary = true;
    } else if (isToday) {
      summaryText = '今天还没记账';
      summaryAction = '记一笔';
      useAccentSummary = false;
    } else if (isFuture) {
      summaryText = '暂无计划';
      summaryAction = '加计划';
      useAccentSummary = false;
    } else {
      summaryText = '这天没有记账';
      summaryAction = '补一笔';
      useAccentSummary = false;
    }

    // 锁定高度以消除空日/有账日切换时的上下跳动（同时随系统字号安全放大）
    final metaHeight = 22 * scale;
    final mainHeight = 50 * scale;
    final hitHeight = (44 * scale).clamp(44.0, 64.0);

    return Padding(
      key: const Key('b2-spotlight'),
      padding: EdgeInsets.fromLTRB(horizontalPadding, 8, horizontalPadding, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: metaHeight,
            child: Padding(
              padding: const EdgeInsets.only(right: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      formatB2DateTitle(day, now: today),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                  if (!isEmpty)
                    Text(
                      '${entries.length} 笔已记',
                      maxLines: 1,
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    )
                  else if (hasUnresolved)
                    Text(
                      '${unresolvedPlans.length} 项待扣',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        color: unresolvedPlans.any((p) => p.isOverdue)
                            ? AppColors.expense
                            : AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: mainHeight,
            child: Padding(
              padding: const EdgeInsets.only(right: 48),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          mainText,
                          style: AppTheme.numeric(
                            size: (isEmpty && isFuture && !hidden)
                                ? 30
                                : 36,
                            letterSpacing: -1.1,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        rightLabel,
                        maxLines: 1,
                        style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                      ),
                      if (!(isFuture && isEmpty))
                        Text(
                          incomeText,
                          maxLines: 1,
                          style: AppTheme.numeric(
                            size: 13.5,
                            weight: FontWeight.w600,
                            color: AppColors.income,
                            letterSpacing: -0.2,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 9),
          Material(
            color: useAccentSummary ? AppColors.accentSoft : AppColors.paperDeep,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: const Key('b2-summary-hit'),
              onTap: onTapSummary,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: hitHeight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: useAccentSummary
                        ? AppColors.accent.withValues(alpha: 0.14)
                        : AppColors.line,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        summaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: useAccentSummary
                              ? AppColors.accent
                              : AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      summaryAction,
                      style: TextStyle(
                        fontSize: 12,
                        color: useAccentSummary
                            ? AppColors.accent
                            : AppColors.muted,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: useAccentSummary
                          ? AppColors.accent
                          : AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.controller,
    required this.hidden,
    required this.onOpenSavings,
    required this.onOpenRecurring,
  });

  final LedgerController controller;
  final bool hidden;
  final VoidCallback onOpenSavings;
  final VoidCallback onOpenRecurring;

  @override
  Widget build(BuildContext context) {
    final summary = controller.summary;
    final period = controller.isCurrentMonth ? '本月' : '当月';
    final pendingCents = controller.pendingPlannedCentsForMonth(
      controller.selectedMonth,
    );
    final topCat = controller.expenseCategoryTotals.isNotEmpty
        ? controller.expenseCategoryTotals.first
        : null;
    final topPct = (topCat != null && summary.expenseCents > 0)
        ? (topCat.amountCents / summary.expenseCents * 100).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${controller.selectedMonth.month}月概览',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const Spacer(),
            Text(
              '${summary.count} 笔',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$period支出',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    hidden ? '••••' : Money.format(summary.expenseCents),
                    style: AppTheme.numeric(size: 34, letterSpacing: -1.1),
                  ),
                ),
              ],
            ),
            if (summary.expenseCents > 0 && topCat != null && !hidden)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.paperDeep,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${topCat.category}占支出 $topPct%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 20,
          runSpacing: 8,
          children: [
            _HeroMetric(
              label: '收入',
              value: hidden ? '••••' : Money.format(summary.incomeCents),
              color: summary.incomeCents > 0 ? AppColors.income : AppColors.ink,
            ),
            _HeroMetric(
              label: '日均支出',
              value: hidden
                  ? '••••'
                  : Money.format(_dailyAverage(summary, controller)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (controller.isCurrentMonth) ...[
          _SavingsLine(
            controller: controller,
            hidden: hidden,
            onTap: onOpenSavings,
          ),
          if (controller.hasTotalAssets) ...[
            const SizedBox(height: 10),
            _NonEssentialBar(
              controller: controller,
              hidden: hidden,
              onTap: onOpenSavings,
            ),
          ],
        ] else
          _BalanceLine(
            netCents: summary.netCents,
            hidden: hidden,
            period: period,
          ),
        if (pendingCents > 0) ...[
          const SizedBox(height: 10),
          InkWell(
            key: const Key('b2-month-pending-line'),
            onTap: onOpenRecurring,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  Transform.rotate(
                    angle: 0.785398,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.muted, width: 1.2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$period待扣计划（不计入支出）',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                  Text(
                    hidden ? '••••' : Money.format(pendingCents),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
  const _BalanceLine({
    required this.netCents,
    required this.hidden,
    this.period = '本月',
  });

  final int netCents;
  final bool hidden;
  final String period;

  @override
  Widget build(BuildContext context) {
    final negative = !hidden && netCents < 0;
    final color = hidden
        ? AppColors.ink
        : negative
        ? AppColors.expense
        : netCents > 0
        ? AppColors.income
        : AppColors.ink;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (negative) ...[
          Icon(Icons.error_outline_rounded, size: 19, color: color),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            hidden
                ? '$period结余 ••••'
                : '$period${negative ? '超支' : '结余'} ${Money.format(netCents.abs())}',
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
  const _SavingsLine({
    required this.controller,
    required this.hidden,
    required this.onTap,
  });

  final LedgerController controller;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final goal = controller.monthGoalCents;
    final net = controller.summary.netCents;
    final gap = goal - net;
    final progress = goal > 0 ? (net / goal).clamp(0.0, 1.0).toDouble() : 0.0;
    final negative = !hidden && net < 0;
    return Material(
      color: negative ? AppColors.expenseSoft : AppColors.incomeSoft,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _BalanceLine(netCents: net, hidden: hidden)),
                  if (goal > 0 && !hidden)
                    Text(
                      '${(progress * 100).toStringAsFixed(progress == 1 ? 0 : 1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: negative ? AppColors.expense : AppColors.income,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                hidden
                    ? '目标 •••• · 差额 ••••'
                    : goal <= 0
                    ? '设置存钱目标 →'
                    : '目标 ${Money.format(goal)} · ${gap > 0 ? '还差' : '超出'} ${Money.format(gap.abs())}',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              if (goal > 0 && !hidden) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  minHeight: 5,
                  value: progress,
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: AppColors.income.withValues(alpha: 0.16),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    negative ? AppColors.expense : AppColors.income,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NonEssentialBar extends StatelessWidget {
  const _NonEssentialBar({
    required this.controller,
    required this.hidden,
    required this.onTap,
  });

  final LedgerController controller;
  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cap = controller.monthlyNonEssentialCapCents;
    final remaining = controller.currentMonthNonEssentialRemainingCents;
    final over = !hidden && remaining < 0;
    final valueColor = hidden
        ? AppColors.ink
        : over
        ? AppColors.expense
        : AppColors.accent;
    return Material(
      key: const Key('b2-non-essential-row'),
      color: over ? AppColors.expenseSoft : AppColors.paperDeep,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Icon(
                Icons.spa_outlined,
                size: 15,
                color: over ? AppColors.expense : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '本月非刚需剩余',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  hidden
                      ? '••••'
                      : over
                      ? '已超 ${Money.format(-remaining)} / 上限 ${Money.format(cap)}'
                      : '${Money.format(remaining)} / 上限 ${Money.format(cap)}',
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: valueColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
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
              size: 15,
              weight: FontWeight.w600,
              color: color,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
      style: TextStyle(fontSize: 13.5, color: AppColors.ink, height: 1.45),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tailLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tailLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.paperDeep,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tailLabel,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
