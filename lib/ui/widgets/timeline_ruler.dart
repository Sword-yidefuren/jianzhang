import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../data/recurring_bill.dart';
import '../theme.dart';

/// 平滑 7 日刻度尺：中间松绿指针固定，日期横向滑动吸附并轻震。
class TimelineRuler extends StatefulWidget {
  const TimelineRuler({
    super.key,
    required this.selectedDay,
    required this.today,
    required this.activeDaysForMonth,
    this.dayMarkerFor,
    required this.onSelectDay,
    required this.onTapActiveDay,
  });

  final DateTime selectedDay;
  final DateTime today;
  final Set<int> Function(DateTime month) activeDaysForMonth;
  final DayMarkerState Function(DateTime day)? dayMarkerFor;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onTapActiveDay;

  @override
  State<TimelineRuler> createState() => _TimelineRulerState();
}

class _TimelineRulerState extends State<TimelineRuler> {
  static final _anchorUtc = DateTime.utc(2000, 1, 1);
  static const int _maxIndex = 73050;

  static int _indexForDay(DateTime day) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(_anchorUtc).inDays.clamp(0, _maxIndex);

  static DateTime _dayForIndex(int index) =>
      DateTime(2000, 1, 1 + index.clamp(0, _maxIndex));

  late final PageController _pageController;
  late int _currentIndex;
  bool _programmatic = false;
  int _animToken = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = _indexForDay(widget.selectedDay);
    _pageController = PageController(
      initialPage: _currentIndex,
      viewportFraction: 1 / 7,
    );
  }

  @override
  void didUpdateWidget(covariant TimelineRuler oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = _indexForDay(widget.selectedDay);
    if (nextIndex == _currentIndex) return;
    final distance = (nextIndex - _currentIndex).abs();
    _currentIndex = nextIndex;
    if (!_pageController.hasClients) return;
    final token = ++_animToken;
    _programmatic = true;
    if (distance <= 14) {
      final duration = Duration(milliseconds: (180 + distance * 28).clamp(180, 440));
      _pageController
          .animateToPage(
            nextIndex,
            duration: duration,
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted && token == _animToken) _programmatic = false;
          });
    } else {
      _pageController.jumpToPage(nextIndex);
      if (token == _animToken) _programmatic = false;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handlePageChanged(int index) {
    if (_programmatic) return;
    if (index == _currentIndex) return;
    _currentIndex = index;
    HapticFeedback.selectionClick();
    widget.onSelectDay(_dayForIndex(index));
  }

  void _handleTapCell(int index, DateTime day) {
    if (index == _currentIndex) {
      widget.onTapActiveDay();
      return;
    }
    widget.onSelectDay(day);
  }

  @override
  Widget build(BuildContext context) {
    final activeCache = <int, Set<int>>{};
    DayMarkerState markerFor(DateTime day) {
      if (widget.dayMarkerFor != null) {
        return widget.dayMarkerFor!(day);
      }
      final key = day.year * 12 + day.month;
      final days = activeCache.putIfAbsent(
        key,
        () => widget.activeDaysForMonth(monthStart(day)),
      );
      return DayMarkerState(hasEntries: days.contains(day.day));
    }

    final scaler = MediaQuery.textScalerOf(context);
    final height = (72 * scaler.scale(14) / 14).clamp(72.0, 96.0);

    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: PageView.builder(
              key: const Key('timeline-ruler-pages'),
              controller: _pageController,
              physics: const PageScrollPhysics(),
              onPageChanged: _handlePageChanged,
              itemBuilder: (context, index) {
                final day = _dayForIndex(index);
                final isSelected = isSameDay(day, widget.selectedDay);
                final isToday = isSameDay(day, widget.today);
                final marker = markerFor(day);
                final labelText = day.day == 1 ? '${day.month}月' : '${day.day}';
                final fgColor = isSelected ? AppColors.accent : AppColors.muted;

                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: '${day.month}月${day.day}日',
                  child: InkWell(
                    onTap: () => _handleTapCell(index, day),
                    borderRadius: BorderRadius.circular(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 14,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < 5; i++)
                                Expanded(
                                  child: Center(
                                    child: Container(
                                      width: 1,
                                      height: i == 2 ? (isSelected ? 0 : 9) : 5,
                                      color: fgColor.withValues(
                                        alpha: i == 2 ? 0.5 : 0.25,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          labelText,
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                          style: TextStyle(
                            fontSize: isSelected ? 17 : 14,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: fgColor,
                            decoration: isToday && !isSelected
                                ? TextDecoration.underline
                                : TextDecoration.none,
                            decorationColor: fgColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: 9,
                          child: _DayMarkerDots(
                            marker: marker,
                            isSelected: isSelected,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // 顶部居中固定指针
          Positioned(
            top: 2,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  width: 2.5,
                  height: 15,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          // 左右柔和渐隐边
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            width: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.paper,
                      AppColors.paper.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    colors: [
                      AppColors.paper,
                      AppColors.paper.withValues(alpha: 0),
                    ],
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

class _DayMarkerDots extends StatelessWidget {
  const _DayMarkerDots({required this.marker, required this.isSelected});

  final DayMarkerState marker;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final hasPending = marker.pendingCount > 0;
    final hasPaid = !hasPending && marker.hasPaidPlan;
    if (!marker.hasEntries && !hasPending && !hasPaid) {
      return const SizedBox.shrink();
    }
    final dotColor = AppColors.accent.withValues(alpha: isSelected ? 1 : 0.78);
    final diamondColor = marker.hasOverdue
        ? AppColors.expense
        : AppColors.accent;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (marker.hasEntries)
          Container(
            width: isSelected ? 5 : 4,
            height: isSelected ? 5 : 4,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        if (marker.hasEntries && (hasPending || hasPaid))
          const SizedBox(width: 3),
        if (hasPending)
          Transform.rotate(
            angle: 0.785398,
            child: Container(
              width: isSelected ? 5.2 : 4.5,
              height: isSelected ? 5.2 : 4.5,
              decoration: BoxDecoration(
                border: Border.all(color: diamondColor, width: 1.2),
              ),
            ),
          )
        else if (hasPaid)
          Icon(
            Icons.check_rounded,
            size: 9,
            color: AppColors.income,
          ),
      ],
    );
  }
}
