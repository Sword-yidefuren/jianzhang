import 'package:flutter/material.dart';

import '../theme.dart';

/// 中式朱砂朱文闲章，用于 B2 素纸首页右上角标示当前月份。
class ChineseSealStamp extends StatelessWidget {
  const ChineseSealStamp({super.key, required this.month});

  final int month;

  @override
  Widget build(BuildContext context) {
    final sealColor = AppColors.isDark
        ? const Color(0xFFD66B61)
        : const Color(0xFFA83228);
    final baseFamily = DefaultTextStyle.of(context).style.fontFamily;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Transform.rotate(
          angle: -0.038,
          child: SizedBox(
            width: 36,
            height: 58,
            child: CustomPaint(
              painter: _SealPainter(
                month: month.clamp(1, 12),
                color: sealColor,
                fallbackFamily: baseFamily,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SealPainter extends CustomPainter {
  _SealPainter({
    required this.month,
    required this.color,
    this.fallbackFamily,
  });

  final int month;
  final Color color;
  final String? fallbackFamily;

  static const _cnMonths = [
    '',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '七',
    '八',
    '九',
    '十',
    '十一',
    '十二',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40.0;
    final sy = size.height / 68.0;
    Offset pt(double x, double y) => Offset(x * sx, y * sy);

    // 手工刀味朱文外框
    final outerPath = Path()
      ..moveTo(5 * sx, 4.6 * sy)
      ..quadraticBezierTo(20 * sx, 3.2 * sy, 35.4 * sx, 5.2 * sy)
      ..quadraticBezierTo(36.6 * sx, 25 * sy, 35.1 * sx, 46 * sy)
      ..lineTo(35.8 * sx, 62.6 * sy)
      ..quadraticBezierTo(20 * sx, 64.4 * sy, 4.8 * sx, 62.4 * sy)
      ..quadraticBezierTo(3.4 * sx, 38 * sy, 4.4 * sx, 17 * sy)
      ..close();

    final outerPaint = Paint()
      ..color = color.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(outerPath, outerPaint);

    // 纤细内栏（轻微断笔感）
    final innerPaint = Paint()
      ..color = color.withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75 * sx;
    canvas.drawLine(pt(8.5, 8.5), pt(31.8, 8.9), innerPaint);
    canvas.drawLine(pt(31.8, 8.9), pt(31.6, 40.0), innerPaint);
    canvas.drawLine(pt(31.6, 43.0), pt(31.6, 58.6), innerPaint);
    canvas.drawLine(pt(31.6, 58.6), pt(8.3, 58.6), innerPaint);
    canvas.drawLine(pt(8.3, 58.6), pt(8.5, 22.0), innerPaint);
    canvas.drawLine(pt(8.5, 19.0), pt(8.5, 8.5), innerPaint);

    // 极细印泥斑点
    final speckPaint = Paint()..color = color.withValues(alpha: 0.28);
    for (final speck in const [
      (9.2, 14.0, 0.9),
      (31.2, 24.0, 0.8),
      (10.4, 49.0, 0.75),
      (29.6, 54.0, 0.95),
      (15.0, 7.4, 0.65),
    ]) {
      canvas.drawCircle(pt(speck.$1, speck.$2), speck.$3 * sx, speckPaint);
    }

    // 竖排中文月份
    final chars = '${_cnMonths[month]}月'.split('');
    final ys = chars.length == 3 ? const [19.0, 35.0, 51.0] : const [25.0, 45.0];
    final fontSize = (chars.length == 3 ? 13.0 : 15.0) * sx;
    final fallbacks = <String>[
      'STKaiti',
      'KaiTi',
      'FangSong',
      'Songti SC',
      'STSong',
      if (fallbackFamily != null && fallbackFamily!.isNotEmpty) fallbackFamily!,
    ];
    for (var i = 0; i < chars.length; i++) {
      final painter = TextPainter(
        text: TextSpan(
          text: chars[i],
          style: TextStyle(
            color: color,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1,
            fontFamily: fallbackFamily,
            fontFamilyFallback: fallbacks,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (size.width - painter.width) / 2;
      final dy = ys[i] * sy - painter.height / 2;
      painter.paint(canvas, Offset(dx, dy));
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _SealPainter oldDelegate) =>
      oldDelegate.month != month ||
      oldDelegate.color != color ||
      oldDelegate.fallbackFamily != fallbackFamily;
}
