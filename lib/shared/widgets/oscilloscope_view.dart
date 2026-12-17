import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class OscilloscopeView extends StatelessWidget {
  const OscilloscopeView({
    super.key,
    required this.waveform,
    this.respWaveform = const [],
    this.peakOffsets = const [],
    this.traceColor = AppColors.mint,
    this.secondaryColor = AppColors.cyan,
    this.height = 190,
    this.emptyHint = 'Awaiting sensor signal...',
  });

  final List<double> waveform;
  final List<double> respWaveform;
  final List<int> peakOffsets;
  final Color traceColor;
  final Color secondaryColor;
  final double height;
  final String emptyHint;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF04070C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _OscilloscopePainter(
                    waveform: waveform,
                    respWaveform: respWaveform,
                    peakOffsets: peakOffsets,
                    traceColor: traceColor,
                    secondaryColor: secondaryColor,
                  ),
                ),
              ),
            ),
            if (waveform.length < 4)
              Center(
                child: Text(
                  emptyHint,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OscilloscopePainter extends CustomPainter {
  _OscilloscopePainter({
    required this.waveform,
    required this.respWaveform,
    required this.peakOffsets,
    required this.traceColor,
    required this.secondaryColor,
  });

  final List<double> waveform;
  final List<double> respWaveform;
  final List<int> peakOffsets;
  final Color traceColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF132033)
      ..strokeWidth = 0.8;

    const cols = 10;
    const rows = 5;
    for (var i = 1; i < cols; i++) {
      final x = size.width * (i / cols);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var j = 1; j < rows; j++) {
      final y = size.height * (j / rows);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Center baseline
    final baselinePaint = Paint()
      ..color = const Color(0xFF1F3352)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      baselinePaint,
    );

    if (waveform.length < 4) return;

    // Optional respiratory envelope trace behind cardiac trace
    if (respWaveform.length >= 4) {
      _drawTrace(
        canvas: canvas,
        size: size,
        samples: respWaveform,
        color: secondaryColor.withValues(alpha: 0.38),
        strokeWidth: 1.4,
        glow: false,
        amplitudeFraction: 0.24,
      );
    }

    final scale = _drawTrace(
      canvas: canvas,
      size: size,
      samples: waveform,
      color: traceColor,
      strokeWidth: 2.1,
      glow: true,
      amplitudeFraction: 0.40,
    );

    // Paint detected beat peak markers
    if (peakOffsets.isNotEmpty) {
      final markerPaint = Paint()
        ..color = AppColors.amber.withValues(alpha: 0.45)
        ..strokeWidth = 1.0;
      final dotPaint = Paint()..color = Colors.white;
      final haloPaint = Paint()..color = AppColors.amber.withValues(alpha: 0.85);

      final n = waveform.length;
      for (final idx in peakOffsets) {
        if (idx < 0 || idx >= n) continue;
        final x = (idx / (n - 1)) * size.width;
        final y = size.height * 0.5 - waveform[idx] * scale;
        canvas.drawLine(Offset(x, 10), Offset(x, size.height - 10), markerPaint);
        canvas.drawCircle(Offset(x, y.clamp(8.0, size.height - 8.0)), 4.2, haloPaint);
        canvas.drawCircle(Offset(x, y.clamp(8.0, size.height - 8.0)), 2.0, dotPaint);
      }
    }
  }

  double _drawTrace({
    required Canvas canvas,
    required Size size,
    required List<double> samples,
    required Color color,
    required double strokeWidth,
    required bool glow,
    required double amplitudeFraction,
  }) {
    var maxAbs = 1e-6;
    for (final v in samples) {
      final a = v.abs();
      if (a > maxAbs) maxAbs = a;
    }
    final scale = (size.height * amplitudeFraction) / maxAbs;
    final path = Path();
    final n = samples.length;

    for (var i = 0; i < n; i++) {
      final x = (i / (n - 1)) * size.width;
      final y = (size.height * 0.5) - samples[i] * scale;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 3.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
      canvas.drawPath(path, glowPaint);
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);

    // Subtle trailing phosphor head dot
    final lastX = size.width - 2;
    final lastY = (size.height * 0.5 - samples.last * scale)
        .clamp(6.0, math.max(6.0, size.height - 6.0))
        .toDouble();
    if (glow) {
      canvas.drawCircle(Offset(lastX, lastY), 3.2, Paint()..color = color);
    }

    return scale;
  }

  @override
  bool shouldRepaint(covariant _OscilloscopePainter oldDelegate) {
    return oldDelegate.traceColor != traceColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        !listEquals(oldDelegate.waveform, waveform) ||
        !listEquals(oldDelegate.respWaveform, respWaveform) ||
        !listEquals(oldDelegate.peakOffsets, peakOffsets);
  }
}
