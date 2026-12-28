import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../domain/categories.dart';
import '../theme.dart';

class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.data,
    required this.direction,
    required this.selectedMonth,
    this.height = 190,
    this.onMonthTap,
    this.hideAmount = false,
  });

  final List<MonthTotal> data;
  final EntryDirection direction;
  final DateTime selectedMonth;
  final double height;
  final ValueChanged<DateTime>? onMonthTap;
  final bool hideAmount;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (data.isEmpty) {
            return Center(
              child: Text(
                '这个时段还没有账目',
                style: TextStyle(color: AppColors.muted),
              ),
            );
          }
          final chartWidth = math.max(constraints.maxWidth, data.length * 48.0);
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: chartWidth,
              height: height,
              child: Stack(
                children: [
                  CustomPaint(
                    size: Size(chartWidth, height),
                    painter: _TrendPainter(
                      data: data,
                      direction: direction,
                      selectedMonth: selectedMonth,
                      hideAmount: hideAmount,
                    ),
                  ),
                  Positioned.fill(
                    child: Row(
                      children: [
                        for (final item in data)
                          Expanded(
                            child: Semantics(
                              button: onMonthTap != null,
                              selected:
                                  item.month.year == selectedMonth.year &&
                                  item.month.month == selectedMonth.month,
                              label: hideAmount
                                  ? '${item.month.year}年${item.month.month}月${direction.label} 金额已隐藏'
                                  : '${item.month.year}年${item.month.month}月${direction.label} '
                                        '${Money.format(direction == EntryDirection.expense ? item.expenseCents : item.incomeCents)}',
                              child: InkWell(
                                onTap: onMonthTap == null
                                    ? null
                                    : () => onMonthTap!(item.month),
                                borderRadius: BorderRadius.circular(8),
                                focusColor: AppColors.accentSoft,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.data,
    required this.direction,
    required this.selectedMonth,
    this.hideAmount = false,
  });

  final List<MonthTotal> data;
  final EntryDirection direction;
  final DateTime selectedMonth;
  final bool hideAmount;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final values = data
        .map(
          (item) => direction == EntryDirection.expense
              ? item.expenseCents
              : item.incomeCents,
        )
        .toList();
    final maxValue = values.reduce(math.max);
    final chartTop = 24.0;
    final chartBottom = size.height - 30;
    final chartHeight = chartBottom - chartTop;
    final slot = size.width / data.length;

    final gridPaint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = chartTop + chartHeight * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final activeColor = AppColors.accent;

    for (var i = 0; i < data.length; i++) {
      final isSelected =
          data[i].month.year == selectedMonth.year &&
          data[i].month.month == selectedMonth.month;
      final ratio = maxValue == 0 ? 0.0 : values[i] / maxValue;
      final barWidth = math.min(slot * 0.42, 34.0);
      final left = slot * i + (slot - barWidth) / 2;
      final barHeight = math
          .max(chartHeight * ratio, values[i] > 0 ? 4.0 : 2.0)
          .toDouble();
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, chartBottom - barHeight, barWidth, barHeight),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
        bottomLeft: const Radius.circular(8),
        bottomRight: const Radius.circular(8),
      );
      final paint = Paint()
        ..color = isSelected
            ? activeColor
            : AppColors.muted.withValues(alpha: values[i] == 0 ? 0.12 : 0.35);
      canvas.drawRRect(rect, paint);

      if (isSelected && values[i] > 0) {
        _paintText(
          canvas,
          hideAmount ? '••••' : Money.format(values[i]),
          Offset(left + barWidth / 2, chartBottom - barHeight - 20),
          TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
          maxWidth: size.width,
          align: TextAlign.center,
        );
      }

      _paintText(
        canvas,
        '${data[i].month.month}月',
        Offset(slot * i + slot / 2, chartBottom + 9),
        TextStyle(
          fontSize: 10.5,
          color: isSelected ? AppColors.ink : AppColors.faint,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
        ),
        maxWidth: size.width,
        align: TextAlign.center,
      );
    }
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor,
    TextStyle style, {
    required double maxWidth,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: ui.TextDirection.ltr,
      textAlign: align,
    )..layout();
    final rawDx = align == TextAlign.center
        ? anchor.dx - painter.width / 2
        : anchor.dx;
    final dx = rawDx
        .clamp(0.0, math.max(0.0, maxWidth - painter.width))
        .toDouble();
    painter.paint(canvas, Offset(dx, anchor.dy));
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.direction != direction ||
      oldDelegate.selectedMonth != selectedMonth ||
      oldDelegate.hideAmount != hideAmount;
}

class MetricCell extends StatelessWidget {
  const MetricCell({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.align = CrossAxisAlignment.start,
  });

  final String label;
  final String value;
  final Color? color;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            letterSpacing: 0.6,
            color: AppColors.faint,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align == CrossAxisAlignment.end
              ? Alignment.centerRight
              : (align == CrossAxisAlignment.center
                    ? Alignment.center
                    : Alignment.centerLeft),
          child: Text(
            value,
            maxLines: 1,
            style: AppTheme.numeric(size: 18, color: color ?? AppColors.ink),
          ),
        ),
      ],
    );
  }
}
