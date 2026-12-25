import 'package:flutter/material.dart';

import '../theme.dart';

/// 简账小助手统一标志：柔和四角星芒 + 右上加号（线稿风格）。
class AssistantMark extends StatelessWidget {
  const AssistantMark({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AssistantMarkPainter(color: color)),
    );
  }
}

class _AssistantMarkPainter extends CustomPainter {
  const _AssistantMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final strokeWidth = 1.85 * s;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 柔和弧线四角星（偏左下，与右上加号形成均衡呼吸感）
    const cx = 10.6;
    const cy = 14.0;
    const rx = 6.9;
    const ry = 7.2;
    const c = 1.45; // 弧度控制点偏移，营造圆润内凹星芒
    final star = Path()
      ..moveTo(cx * s, (cy - ry) * s)
      ..cubicTo(
        (cx + c) * s,
        (cy - c) * s,
        (cx + c) * s,
        (cy - c) * s,
        (cx + rx) * s,
        cy * s,
      )
      ..cubicTo(
        (cx + c) * s,
        (cy + c) * s,
        (cx + c) * s,
        (cy + c) * s,
        cx * s,
        (cy + ry) * s,
      )
      ..cubicTo(
        (cx - c) * s,
        (cy + c) * s,
        (cx - c) * s,
        (cy + c) * s,
        (cx - rx) * s,
        cy * s,
      )
      ..cubicTo(
        (cx - c) * s,
        (cy - c) * s,
        (cx - c) * s,
        (cy - c) * s,
        cx * s,
        (cy - ry) * s,
      )
      ..close();
    canvas.drawPath(star, stroke);

    // 右上小加号
    const px = 18.4;
    const py = 6.2;
    const arm = 2.65;
    canvas.drawLine(
      Offset((px - arm) * s, py * s),
      Offset((px + arm) * s, py * s),
      stroke,
    );
    canvas.drawLine(
      Offset(px * s, (py - arm) * s),
      Offset(px * s, (py + arm) * s),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AssistantMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 首页小助手悬浮按钮（保留类名避免影响既有调用点）。
class PaperCraneFab extends StatelessWidget {
  const PaperCraneFab({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = AppColors.isDark
        ? AppColors.accent.withValues(alpha: 0.28)
        : AppColors.accent.withValues(alpha: 0.18);
    return Tooltip(
      message: '简账小助手',
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: (AppColors.isDark ? Colors.black : AppColors.accent)
                  .withValues(alpha: AppColors.isDark ? 0.36 : 0.14),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Center(
                child: AssistantMark(color: AppColors.accent, size: 24),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
