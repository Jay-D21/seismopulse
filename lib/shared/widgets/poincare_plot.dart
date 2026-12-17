import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/dsp/hrv_metrics.dart';
import '../../core/theme/app_theme.dart';

/// Non-linear Poincaré HRV Phase-Space Scatter Plot (`IBI[n]` vs `IBI[n+1]`).
/// Visualizes parasympathetic instantaneous scatter (SD1) vs long-term (SD2).
class PoincarePlot extends StatelessWidget {
  const PoincarePlot({
    super.key,
    required this.ibiMs,
    this.height = 176,
  });

  final List<double> ibiMs;
  final double height;

  @override
  Widget build(BuildContext context) {
    final metrics = HrvCalculator.computePoincare(ibiMs);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'POINCARÉ HRV GEOMETRY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: AppColors.textMuted,
                ),
              ),
              Text(
                'SD1 ${metrics.sd1Ms.toStringAsFixed(1)} · SD2 ${metrics.sd2Ms.toStringAsFixed(1)} ms',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.mint,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: height,
            width: double.infinity,
            child: ibiMs.length < 3
                ? const Center(
                    child: Text(
                      'Requires at least 3 beat intervals',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : CustomPaint(
                    painter: _PoincarePainter(
                      ibiMs: ibiMs,
                      metrics: metrics,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PoincarePainter extends CustomPainter {
  _PoincarePainter({required this.ibiMs, required this.metrics});

  final List<double> ibiMs;
  final PoincareMetrics metrics;

  @override
  void paint(Canvas canvas, Size size) {
    if (ibiMs.length < 2) return;

    var minIbi = ibiMs.first;
    var maxIbi = ibiMs.first;
    var sum = 0.0;
    for (final v in ibiMs) {
      if (v < minIbi) minIbi = v;
      if (v > maxIbi) maxIbi = v;
      sum += v;
    }
    final mean = sum / ibiMs.length;
    final pad = math.max(35.0, (maxIbi - minIbi) * 0.25);
    final lo = minIbi - pad;
    final hi = maxIbi + pad;
    final span = math.max(1.0, hi - lo);

    final side = math.min(size.width, size.height);
    final offsetX = (size.width - side) * 0.5;
    final offsetY = (size.height - side) * 0.5;

    Offset toCanvas(double xMs, double yMs) {
      final nx = ((xMs - lo) / span).clamp(0.0, 1.0);
      final ny = ((yMs - lo) / span).clamp(0.0, 1.0);
      return Offset(
        offsetX + nx * side,
        offsetY + (1.0 - ny) * side,
      );
    }

    // Plot bounding frame & subtle crosshair grid
    final frameRect = Rect.fromLTWH(offsetX, offsetY, side, side);
    canvas.drawRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF132033)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Line of identity (IBI[n] == IBI[n+1])
    canvas.drawLine(
      toCanvas(lo, lo),
      toCanvas(hi, hi),
      Paint()
        ..color = AppColors.textMuted.withValues(alpha: 0.45)
        ..strokeWidth = 1.0,
    );

    // SD1/SD2 confidence ellipse rotated 45 deg around (mean, mean)
    final center = toCanvas(mean, mean);
    final pxPerMs = side / span;
    final rx = math.max(4.0, metrics.sd2Ms * pxPerMs * 1.4);
    final ry = math.max(4.0, metrics.sd1Ms * pxPerMs * 1.4);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 4.0);
    final ellipseRect = Rect.fromCenter(
      center: Offset.zero,
      width: rx * 2.0,
      height: ry * 2.0,
    );
    canvas.drawOval(
      ellipseRect,
      Paint()..color = AppColors.mint.withValues(alpha: 0.09),
    );
    canvas.drawOval(
      ellipseRect,
      Paint()
        ..color = AppColors.mint.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();

    // Connect successive Poincaré points subtly and draw glowing beat nodes
    final pathPaint = Paint()
      ..color = AppColors.cyan.withValues(alpha: 0.25)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final dotHalo = Paint()..color = AppColors.cyan.withValues(alpha: 0.55);
    final dotCore = Paint()..color = Colors.white;

    final path = Path();
    for (var i = 0; i < ibiMs.length - 1; i++) {
      final pt = toCanvas(ibiMs[i], ibiMs[i + 1]);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawCircle(pt, 4.2, dotHalo);
      canvas.drawCircle(pt, 1.9, dotCore);
    }
    canvas.drawPath(path, pathPaint);
  }

  @override
  bool shouldRepaint(covariant _PoincarePainter oldDelegate) =>
      !listEquals(oldDelegate.ibiMs, ibiMs);
}
