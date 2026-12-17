import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Beat-to-beat Inter-Beat Interval (IBI) tachogram showing live Respiratory
/// Sinus Arrhythmia (RSA) rhythm undulations in milliseconds.
class IbiTachogramView extends StatelessWidget {
  const IbiTachogramView({
    super.key,
    required this.ibiMs,
    this.height = 190,
    this.accent = AppColors.cyan,
  });

  final List<double> ibiMs;
  final double height;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF04070C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'BEAT-TO-BEAT IBI TACHOGRAM (RSA)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: AppColors.textMuted,
                ),
              ),
              Text(
                ibiMs.isNotEmpty
                    ? 'Last ${ibiMs.last.toStringAsFixed(0)} ms'
                    : '-- ms',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ibiMs.length < 3
                ? const Center(
                    child: Text(
                      'Acquiring at least 3 valid beat intervals...',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : CustomPaint(
                    size: Size.infinite,
                    painter: _TachogramPainter(ibiMs: ibiMs, accent: accent),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TachogramPainter extends CustomPainter {
  _TachogramPainter({required this.ibiMs, required this.accent});

  final List<double> ibiMs;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (ibiMs.length < 2) return;

    final recent = ibiMs.length > 40 ? ibiMs.sublist(ibiMs.length - 40) : ibiMs;
    var minV = recent.first;
    var maxV = recent.first;
    for (final v in recent) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    final pad = math.max(25.0, (maxV - minV) * 0.22);
    final lo = minV - pad;
    final hi = maxV + pad;
    final span = math.max(1.0, hi - lo);

    final gridPaint = Paint()
      ..color = const Color(0xFF132033)
      ..strokeWidth = 0.8;
    for (var i = 1; i < 4; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final path = Path();
    final fillPath = Path();
    final points = <Offset>[];
    for (var i = 0; i < recent.length; i++) {
      final x = (i / (recent.length - 1)) * size.width;
      final norm = ((recent[i] - lo) / span).clamp(0.0, 1.0);
      final y = size.height - norm * size.height;
      final pt = Offset(x, y);
      points.add(pt);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: 0.24),
            accent.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotPaint = Paint()..color = Colors.white;
    final haloPaint = Paint()..color = accent.withValues(alpha: 0.55);
    for (final pt in points) {
      canvas.drawCircle(pt, 3.6, haloPaint);
      canvas.drawCircle(pt, 1.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TachogramPainter oldDelegate) =>
      oldDelegate.accent != accent || !listEquals(oldDelegate.ibiMs, ibiMs);
}
