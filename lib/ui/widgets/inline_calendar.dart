import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../data/recurring_bill.dart';
import '../theme.dart';

/// 在顶部时间轴区内向下展开的简洁月历：左右滑翻月，单点选中并收起。
class InlineMonthCalendar extends StatefulWidget {
  const InlineMonthCalendar({
    super.key,
    required this.selectedDay,
    required this.today,
    required this.activeDaysForMonth,
    this.dayMarkerFor,
    required this.onPickDay,
    required this.onCollapse,
  });

  final DateTime selectedDay;
  final DateTime today;
  final Set<int> Function(DateTime month) activeDaysForMonth;
  final DayMarkerState Function(DateTime day)? dayMarkerFor;
  final ValueChanged<DateTime> onPickDay;
  final VoidCallback onCollapse;

  @override
  State<InlineMonthCalendar> createState() => _InlineMonthCalendarState();
}

class _InlineMonthCalendarState extends State<InlineMonthCalendar> {
  late DateTime _viewMonth;

  @override
  void initState() {
    super.initState();
    _viewMonth = monthStart(widget.selectedDay);
  }

  @override
  void didUpdateWidget(covariant InlineMonthCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isSameMonth(oldWidget.selectedDay, widget.selectedDay)) {
      _viewMonth = monthStart(widget.selectedDay);
    }
  }

  void _shift(int delta) {
    setState(() => _viewMonth = addMonths(_viewMonth, delta));
  }

  @override
  Widget build(BuildContext context) {
    final firstDay = monthStart(_viewMonth);
    final leadingEmpty = firstDay.weekday - 1; // 周一为 0
    final totalDays = daysInMonth(_viewMonth);
    final activeDays = widget.activeDaysForMonth(_viewMonth);
    final isViewCurrent = isSameMonth(_viewMonth, widget.today);
    final totalCells = leadingEmpty + totalDays;
    final rows = (totalCells / 7).ceil();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 180) return;
          _shift(velocity < 0 ? 1 : -1);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '上个月',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shift(-1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                ),
                Text(
                  monthLabel(_viewMonth),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shift(1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
                const Spacer(),
                if (!isViewCurrent)
                  TextButton(
                    onPressed: () => setState(
                      () => _viewMonth = monthStart(widget.today),
                    ),
                    child: Text(
                      '回今天',
                      style: TextStyle(fontSize: 12, color: AppColors.accent),
                    ),
                  ),
                TextButton(
                  onPressed: widget.onCollapse,
                  child: Text(
                    '收起',
                    style: TextStyle(fontSize: 12, color: AppColors.accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          w,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            for (var r = 0; r < rows; r++)
              Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: _buildCell(
                        r * 7 + c - leadingEmpty + 1,
                        totalDays,
                        activeDays,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCell(int dayNum, int totalDays, Set<int> activeDays) {
    if (dayNum < 1 || dayNum > totalDays) {
      return const SizedBox(height: 42);
    }
    final date = DateTime(_viewMonth.year, _viewMonth.month, dayNum);
    final selected = isSameDay(date, widget.selectedDay);
    final isToday = isSameDay(date, widget.today);
    final marker = widget.dayMarkerFor != null
        ? widget.dayMarkerFor!(date)
        : DayMarkerState(hasEntries: activeDays.contains(dayNum));
    final hasPending = marker.pendingCount > 0;
    final hasPaid = !hasPending && marker.hasPaidPlan;
    final dotColor = selected ? AppColors.onPanel : AppColors.accent;
    final diamondColor = selected
        ? AppColors.onPanel
        : (marker.hasOverdue ? AppColors.expense : AppColors.accent);
    final checkColor = selected ? AppColors.onPanel : AppColors.income;

    return InkWell(
      onTap: () => widget.onPickDay(date),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 42,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$dayNum',
              style: TextStyle(
                fontSize: 13,
                fontWeight:
                    selected || isToday ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.onPanel : AppColors.ink,
                decoration: isToday && !selected
                    ? TextDecoration.underline
                    : TextDecoration.none,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 8,
              child: (!marker.hasEntries && !hasPending && !hasPaid)
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (marker.hasEntries)
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (marker.hasEntries && (hasPending || hasPaid))
                          const SizedBox(width: 2.5),
                        if (hasPending)
                          Transform.rotate(
                            angle: 0.785398,
                            child: Container(
                              width: 4.5,
                              height: 4.5,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: diamondColor,
                                  width: 1.2,
                                ),
                              ),
                            ),
                          )
                        else if (hasPaid)
                          Icon(
                            Icons.check_rounded,
                            size: 8.5,
                            color: checkColor,
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
