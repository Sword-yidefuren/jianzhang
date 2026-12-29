import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

const String defaultAssistantIconId = 'gemini_duo';

class AssistantIconPreset {
  const AssistantIconPreset({required this.id, required this.name});

  final String id;
  final String name;
}

const assistantIconPresets = <AssistantIconPreset>[
  AssistantIconPreset(id: 'gemini_duo', name: '双子星辉'),
  AssistantIconPreset(id: 'cat_gemini', name: '星核猫猫'),
  AssistantIconPreset(id: 'cat_smile', name: '星耳猫猫'),
  AssistantIconPreset(id: 'cat_peek', name: '探头猫猫'),
  AssistantIconPreset(id: 'cat_moon', name: '新月猫影'),
  AssistantIconPreset(id: 'cat_paw', name: '星迹猫爪'),
  AssistantIconPreset(id: 'gemini_orbit', name: '环星轨'),
  AssistantIconPreset(id: 'gemini_seal', name: '菱镜星印'),
  AssistantIconPreset(id: 'quill_spark', name: '笔尖星记'),
  AssistantIconPreset(id: 'coin_star', name: '玉璧星印'),
  AssistantIconPreset(id: 'abacus', name: '墨韵算珠'),
];

AssistantIconPreset assistantIconById(String id) {
  return assistantIconPresets.firstWhere(
    (preset) => preset.id == id,
    orElse: () => assistantIconPresets.first,
  );
}

/// 简账小助手统一标志：支持 11 款可切换矢量图标（默认「双子星辉」）。
class AssistantMark extends StatelessWidget {
  const AssistantMark({
    super.key,
    required this.color,
    this.size = 24,
    this.iconId = defaultAssistantIconId,
  });

  final Color color;
  final double size;
  final String iconId;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AssistantMarkPainter(color: color, iconId: iconId),
      ),
    );
  }
}

class _AssistantMarkPainter extends CustomPainter {
  const _AssistantMarkPainter({required this.color, required this.iconId});

  final Color color;
  final String iconId;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    switch (iconId) {
      case 'cat_gemini':
        _paintCatGemini(canvas, s);
      case 'cat_smile':
        _paintCatSmile(canvas, s);
      case 'cat_peek':
        _paintCatPeek(canvas, s);
      case 'cat_moon':
        _paintCatMoon(canvas, s);
      case 'cat_paw':
        _paintCatPaw(canvas, s);
      case 'gemini_orbit':
        _paintGeminiOrbit(canvas, s);
      case 'gemini_seal':
        _paintGeminiSeal(canvas, s);
      case 'quill_spark':
        _paintQuillSpark(canvas, s);
      case 'coin_star':
        _paintCoinStar(canvas, s);
      case 'abacus':
        _paintAbacus(canvas, s);
      case 'gemini_duo':
      default:
        _paintGeminiDuo(canvas, s);
    }
  }

  Paint _stroke(double s, double width, {double alpha = 1.0}) => Paint()
    ..color = alpha == 1.0 ? color : color.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width * s
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _fill({double alpha = 1.0}) => Paint()
    ..color = alpha == 1.0 ? color : color.withValues(alpha: alpha)
    ..style = PaintingStyle.fill;

  Path _starPath(
    double s,
    double cx,
    double cy,
    double rx,
    double ry, {
    double waistX = 0.08,
    double waistY = 0.56,
  }) {
    final dx = rx * waistX;
    final dy = ry * waistY;
    return Path()
      ..moveTo(cx * s, (cy - ry) * s)
      ..cubicTo(
        (cx + dx) * s,
        (cy - dy) * s,
        (cx + dy) * s,
        (cy - dx) * s,
        (cx + rx) * s,
        cy * s,
      )
      ..cubicTo(
        (cx + dy) * s,
        (cy + dx) * s,
        (cx + dx) * s,
        (cy + dy) * s,
        cx * s,
        (cy + ry) * s,
      )
      ..cubicTo(
        (cx - dx) * s,
        (cy + dy) * s,
        (cx - dy) * s,
        (cy + dx) * s,
        (cx - rx) * s,
        cy * s,
      )
      ..cubicTo(
        (cx - dy) * s,
        (cy - dx) * s,
        (cx - dx) * s,
        (cy - dy) * s,
        cx * s,
        (cy - ry) * s,
      )
      ..close();
  }

  void _paintGeminiDuo(Canvas canvas, double s) {
    final mainStar = _starPath(
      s,
      10.2,
      13.0,
      7.4,
      7.6,
      waistX: 0.06,
      waistY: 0.60,
    );
    canvas.drawPath(mainStar, _fill(alpha: 0.16));
    canvas.drawPath(mainStar, _stroke(s, 1.65));
    canvas.drawPath(_starPath(s, 18.2, 6.2, 3.0, 3.0), _fill());
  }

  void _paintCatGemini(Canvas canvas, double s) {
    final head = Path()
      ..moveTo(4.5 * s, 13.8 * s)
      ..cubicTo(4.5 * s, 11.2 * s, 5.4 * s, 9.0 * s, 6.2 * s, 7.2 * s)
      ..lineTo(7.2 * s, 4.1 * s)
      ..cubicTo(7.4 * s, 3.5 * s, 8.1 * s, 3.4 * s, 8.5 * s, 3.9 * s)
      ..lineTo(10.7 * s, 6.7 * s)
      ..cubicTo(11.5 * s, 6.5 * s, 12.5 * s, 6.5 * s, 13.3 * s, 6.7 * s)
      ..lineTo(15.5 * s, 3.9 * s)
      ..cubicTo(15.9 * s, 3.4 * s, 16.6 * s, 3.5 * s, 16.8 * s, 4.1 * s)
      ..lineTo(17.8 * s, 7.2 * s)
      ..cubicTo(18.6 * s, 9.0 * s, 19.5 * s, 11.2 * s, 19.5 * s, 13.8 * s)
      ..cubicTo(19.5 * s, 17.8 * s, 16.3 * s, 20.1 * s, 12.0 * s, 20.1 * s)
      ..cubicTo(7.7 * s, 20.1 * s, 4.5 * s, 17.8 * s, 4.5 * s, 13.8 * s)
      ..close();
    canvas.drawPath(head, _fill(alpha: 0.11));
    canvas.drawPath(head, _stroke(s, 1.65));
    canvas.drawPath(_starPath(s, 12.0, 13.5, 3.9, 4.0), _fill());
  }

  void _paintCatSmile(Canvas canvas, double s) {
    final head = Path()
      ..moveTo(3.8 * s, 14.2 * s)
      ..cubicTo(3.8 * s, 11.7 * s, 4.6 * s, 9.7 * s, 5.4 * s, 8.2 * s)
      ..lineTo(6.3 * s, 5.4 * s)
      ..cubicTo(6.5 * s, 4.8 * s, 7.2 * s, 4.7 * s, 7.6 * s, 5.2 * s)
      ..lineTo(9.6 * s, 7.7 * s)
      ..cubicTo(10.5 * s, 7.5 * s, 11.5 * s, 7.5 * s, 12.4 * s, 7.7 * s)
      ..lineTo(14.4 * s, 5.2 * s)
      ..cubicTo(14.8 * s, 4.7 * s, 15.5 * s, 4.8 * s, 15.7 * s, 5.4 * s)
      ..lineTo(16.6 * s, 8.2 * s)
      ..cubicTo(17.4 * s, 9.7 * s, 18.2 * s, 11.7 * s, 18.2 * s, 14.2 * s)
      ..cubicTo(18.2 * s, 17.9 * s, 15.2 * s, 20.0 * s, 11.0 * s, 20.0 * s)
      ..cubicTo(6.8 * s, 20.0 * s, 3.8 * s, 17.9 * s, 3.8 * s, 14.2 * s)
      ..close();
    canvas.drawPath(head, _fill(alpha: 0.10));
    canvas.drawPath(head, _stroke(s, 1.6));

    final eyeStroke = _stroke(s, 1.6);
    final leftEye = Path()
      ..moveTo(7.3 * s, 13.4 * s)
      ..quadraticBezierTo(8.4 * s, 12.0 * s, 9.5 * s, 13.4 * s);
    final rightEye = Path()
      ..moveTo(12.5 * s, 13.4 * s)
      ..quadraticBezierTo(13.6 * s, 12.0 * s, 14.7 * s, 13.4 * s);
    canvas.drawPath(leftEye, eyeStroke);
    canvas.drawPath(rightEye, eyeStroke);
    canvas.drawCircle(Offset(11.0 * s, 15.7 * s), 0.95 * s, _fill());
    canvas.drawPath(_starPath(s, 18.6, 6.2, 3.2, 3.2), _fill());
  }

  void _paintCatPeek(Canvas canvas, double s) {
    final headFill = Path()
      ..moveTo(5.2 * s, 18.2 * s)
      ..cubicTo(5.2 * s, 14.6 * s, 5.8 * s, 11.8 * s, 6.6 * s, 10.0 * s)
      ..lineTo(7.6 * s, 6.6 * s)
      ..cubicTo(7.8 * s, 6.0 * s, 8.5 * s, 5.9 * s, 8.9 * s, 6.4 * s)
      ..lineTo(11.1 * s, 9.1 * s)
      ..cubicTo(11.7 * s, 9.0 * s, 12.3 * s, 9.0 * s, 12.9 * s, 9.1 * s)
      ..lineTo(15.1 * s, 6.4 * s)
      ..cubicTo(15.5 * s, 5.9 * s, 16.2 * s, 6.0 * s, 16.4 * s, 6.6 * s)
      ..lineTo(17.4 * s, 10.0 * s)
      ..cubicTo(18.2 * s, 11.8 * s, 18.8 * s, 14.6 * s, 18.8 * s, 18.2 * s);
    canvas.drawPath(Path.from(headFill)..close(), _fill(alpha: 0.11));
    canvas.drawPath(headFill, _stroke(s, 1.6));

    canvas.drawCircle(Offset(9.2 * s, 14.3 * s), 1.2 * s, _fill());
    canvas.drawCircle(Offset(14.8 * s, 14.3 * s), 1.2 * s, _fill());
    canvas.drawLine(Offset(3.0 * s, 18.2 * s), Offset(21.0 * s, 18.2 * s), _stroke(s, 1.6));

    final leftPaw = Rect.fromLTRB(7.6 * s, 16.9 * s, 10.6 * s, 19.5 * s);
    final rightPaw = Rect.fromLTRB(13.4 * s, 16.9 * s, 16.4 * s, 19.5 * s);
    canvas.drawArc(leftPaw, math.pi, math.pi, false, _fill(alpha: 0.2));
    canvas.drawArc(leftPaw, math.pi, math.pi, false, _stroke(s, 1.4));
    canvas.drawArc(rightPaw, math.pi, math.pi, false, _fill(alpha: 0.2));
    canvas.drawArc(rightPaw, math.pi, math.pi, false, _stroke(s, 1.4));

    canvas.drawPath(_starPath(s, 19.4, 5.2, 2.5, 2.5), _fill());
  }

  void _paintCatMoon(Canvas canvas, double s) {
    final moon = Path()
      ..moveTo(15.8 * s, 18.6 * s)
      ..arcToPoint(
        Offset(14.9 * s, 4.7 * s),
        radius: Radius.circular(7.6 * s),
        clockwise: true,
        largeArc: true,
      )
      ..lineTo(14.4 * s, 7.6 * s)
      ..cubicTo(14.3 * s, 8.0 * s, 13.8 * s, 8.1 * s, 13.5 * s, 7.8 * s)
      ..lineTo(12.0 * s, 6.2 * s)
      ..arcToPoint(
        Offset(16.5 * s, 16.6 * s),
        radius: Radius.circular(5.8 * s),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(18.9 * s, 15.8 * s),
        radius: Radius.circular(6.8 * s),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(15.8 * s, 18.6 * s),
        radius: Radius.circular(7.6 * s),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(moon, _fill(alpha: 0.16));
    canvas.drawPath(moon, _stroke(s, 1.6));
    canvas.drawPath(_starPath(s, 17.8, 7.0, 2.6, 2.6), _fill());
  }

  void _paintCatPaw(Canvas canvas, double s) {
    final toeFill = _fill(alpha: 0.14);
    final toeStroke = _stroke(s, 1.5);
    for (final toe in const [(7.4, 9.2, 2.0), (12.0, 6.4, 2.1), (16.6, 9.2, 2.0)]) {
      final center = Offset(toe.$1 * s, toe.$2 * s);
      canvas.drawCircle(center, toe.$3 * s, toeFill);
      canvas.drawCircle(center, toe.$3 * s, toeStroke);
    }
    final pad = Path()
      ..moveTo(7.2 * s, 15.6 * s)
      ..cubicTo(7.2 * s, 12.6 * s, 9.3 * s, 11.2 * s, 12.0 * s, 11.2 * s)
      ..cubicTo(14.7 * s, 11.2 * s, 16.8 * s, 12.6 * s, 16.8 * s, 15.6 * s)
      ..cubicTo(16.8 * s, 18.0 * s, 15.2 * s, 19.6 * s, 13.4 * s, 19.6 * s)
      ..cubicTo(12.8 * s, 19.6 * s, 12.4 * s, 19.1 * s, 12.0 * s, 19.1 * s)
      ..cubicTo(11.6 * s, 19.1 * s, 11.2 * s, 19.6 * s, 10.6 * s, 19.6 * s)
      ..cubicTo(8.8 * s, 19.6 * s, 7.2 * s, 18.0 * s, 7.2 * s, 15.6 * s)
      ..close();
    canvas.drawPath(pad, _fill(alpha: 0.14));
    canvas.drawPath(pad, _stroke(s, 1.55));
    canvas.drawPath(_starPath(s, 12.0, 15.4, 2.0, 2.2), _fill());
  }

  void _paintGeminiOrbit(Canvas canvas, double s) {
    canvas.save();
    canvas.translate(12.0 * s, 12.0 * s);
    canvas.rotate(-26 * math.pi / 180);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 18.8 * s, height: 7.6 * s),
      _stroke(s, 1.45, alpha: 0.72),
    );
    canvas.restore();
    canvas.drawPath(_starPath(s, 12.0, 12.0, 6.0, 6.8), _fill());
    canvas.drawCircle(Offset(19.6 * s, 8.2 * s), 1.4 * s, _fill());
  }

  void _paintGeminiSeal(Canvas canvas, double s) {
    canvas.save();
    canvas.translate(12.0 * s, 12.0 * s);
    canvas.rotate(math.pi / 4);
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 14.4 * s, height: 14.4 * s),
      Radius.circular(3.4 * s),
    );
    canvas.drawRRect(rect, _fill(alpha: 0.12));
    canvas.drawRRect(rect, _stroke(s, 1.6));
    canvas.restore();
    canvas.drawPath(_starPath(s, 12.0, 12.0, 4.3, 4.6), _fill());
  }

  void _paintQuillSpark(Canvas canvas, double s) {
    final nib = Path()
      ..moveTo(12.0 * s, 3.6 * s)
      ..lineTo(18.2 * s, 13.0 * s)
      ..lineTo(14.5 * s, 19.6 * s)
      ..lineTo(9.5 * s, 19.6 * s)
      ..lineTo(5.8 * s, 13.0 * s)
      ..close();
    canvas.drawPath(nib, _fill(alpha: 0.13));
    canvas.drawPath(nib, _stroke(s, 1.6));
    canvas.drawLine(
      Offset(12.0 * s, 3.6 * s),
      Offset(12.0 * s, 11.2 * s),
      _stroke(s, 1.5),
    );
    canvas.drawCircle(Offset(12.0 * s, 12.4 * s), 1.5 * s, _fill());
    canvas.drawPath(_starPath(s, 18.6, 5.4, 2.2, 2.2), _fill());
  }

  void _paintCoinStar(Canvas canvas, double s) {
    final center = Offset(11.4 * s, 12.6 * s);
    canvas.drawCircle(center, 7.8 * s, _fill(alpha: 0.13));
    canvas.drawCircle(center, 7.8 * s, _stroke(s, 1.65));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 5.6 * s, height: 5.6 * s),
        Radius.circular(1.2 * s),
      ),
      _stroke(s, 1.55),
    );
    canvas.drawPath(_starPath(s, 18.8, 5.6, 2.8, 2.8), _fill());
  }

  void _paintAbacus(Canvas canvas, double s) {
    final frame = RRect.fromRectAndRadius(
      Rect.fromLTWH(3.5 * s, 4.8 * s, 17.0 * s, 14.4 * s),
      Radius.circular(3.0 * s),
    );
    canvas.drawRRect(frame, _fill(alpha: 0.09));
    canvas.drawRRect(frame, _stroke(s, 1.65));
    canvas.drawLine(Offset(3.5 * s, 9.9 * s), Offset(20.5 * s, 9.9 * s), _stroke(s, 1.4));
    canvas.drawLine(Offset(3.5 * s, 14.3 * s), Offset(20.5 * s, 14.3 * s), _stroke(s, 1.4));
    final beadFill = _fill();
    for (final pos in const [(9.2, 9.9), (15.2, 9.9), (7.8, 14.3), (12.6, 14.3)]) {
      canvas.drawCircle(Offset(pos.$1 * s, pos.$2 * s), 1.9 * s, beadFill);
    }
  }

  @override
  bool shouldRepaint(covariant _AssistantMarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.iconId != iconId;
}

/// 首页小助手悬浮按钮（随主题配色与所选图标联动）。
class PaperCraneFab extends StatelessWidget {
  const PaperCraneFab({
    super.key,
    required this.onTap,
    this.iconId = defaultAssistantIconId,
  });

  final VoidCallback onTap;
  final String iconId;

  @override
  Widget build(BuildContext context) {
    final borderColor = AppColors.accent.withValues(
      alpha: AppColors.isDark ? 0.35 : 0.22,
    );
    return Tooltip(
      message: '简账小助手',
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: AppColors.isDark ? 0.38 : 0.11,
              ),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: 1.1),
              ),
              child: Center(
                child: AssistantMark(
                  color: AppColors.accent,
                  size: 25,
                  iconId: iconId,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
