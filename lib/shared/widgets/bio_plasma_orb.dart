import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/app_theme.dart';

/// Real-time Impeller GLSL Bio-Plasma Shader Orb driven by respiratory
/// breath phase [0..1], coherence score [0..1], and beat shockwave ripples.
class BioPlasmaOrb extends StatefulWidget {
  const BioPlasmaOrb({
    super.key,
    required this.breathPhase,
    required this.coherence,
    required this.pulseImpulse,
    this.size = 270,
    this.centerLabel = '',
    this.subLabel = '',
  });

  final double breathPhase;
  final double coherence;
  final double pulseImpulse;
  final double size;
  final String centerLabel;
  final String subLabel;

  @override
  State<BioPlasmaOrb> createState() => _BioPlasmaOrbState();
}

class _BioPlasmaOrbState extends State<BioPlasmaOrb>
    with SingleTickerProviderStateMixin {
  ui.FragmentProgram? _program;
  late final Ticker _ticker;
  double _timeSec = 0.0;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _ticker = createTicker((elapsed) {
      if (mounted) {
        setState(() {
          _timeSec = elapsed.inMicroseconds / 1e6;
        });
      }
    })..start();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/bio_plasma.frag');
      if (mounted) {
        setState(() => _program = program);
      }
    } catch (_) {
      // Fallback canvas renderer activates automatically in headless tests
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: ClipOval(
              child: CustomPaint(
                size: Size(widget.size, widget.size),
                painter: _BioPlasmaPainter(
                  program: _program,
                  timeSec: _timeSec,
                  breathPhase: widget.breathPhase,
                  coherence: widget.coherence,
                  pulseImpulse: widget.pulseImpulse,
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.centerLabel.isNotEmpty)
                Text(
                  widget.centerLabel,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: Colors.white,
                    shadows: [
                      Shadow(color: Colors.black54, blurRadius: 10),
                    ],
                  ),
                ),
              if (widget.subLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.subLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.85),
                      fontFeatures: AppTheme.tabularFigures,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 8),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BioPlasmaPainter extends CustomPainter {
  _BioPlasmaPainter({
    required this.program,
    required this.timeSec,
    required this.breathPhase,
    required this.coherence,
    required this.pulseImpulse,
  });

  final ui.FragmentProgram? program;
  final double timeSec;
  final double breathPhase;
  final double coherence;
  final double pulseImpulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (program != null) {
      final shader = program!.fragmentShader();
      shader.setFloat(0, size.width);
      shader.setFloat(1, size.height);
      shader.setFloat(2, timeSec);
      shader.setFloat(3, breathPhase.clamp(0.0, 1.0));
      shader.setFloat(4, coherence.clamp(0.0, 1.0));
      shader.setFloat(5, pulseImpulse.clamp(0.0, 1.0));
      canvas.drawRect(
        Offset.zero & size,
        Paint()..shader = shader,
      );
      final targetR = size.shortestSide * 0.37;
      canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        targetR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = Color.lerp(
            AppColors.amber,
            AppColors.mint,
            coherence.clamp(0.0, 1.0),
          )!
              .withValues(alpha: 0.22),
      );
      return;
    }

    // Pure-Canvas fallback for environments without FragmentProgram support
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = size.shortestSide * (0.24 + 0.16 * breathPhase.clamp(0.0, 1.0));
    final color = Color.lerp(
      AppColors.amber,
      AppColors.mint,
      coherence.clamp(0.0, 1.0),
    )!;
    final secondary = Color.lerp(
      AppColors.violet,
      AppColors.cyan,
      coherence.clamp(0.0, 1.0),
    )!;

    canvas.drawCircle(
      center,
      baseR + 26,
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );
    canvas.drawCircle(
      center,
      baseR,
      Paint()
        ..shader = RadialGradient(
          colors: [color, secondary.withValues(alpha: 0.7), AppColors.obsidian],
          stops: const [0.25, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: baseR)),
    );
    if (pulseImpulse > 0.02) {
      final rippleR = baseR + (1.0 - pulseImpulse) * 32.0;
      canvas.drawCircle(
        center,
        rippleR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = color.withValues(alpha: math.min(1.0, pulseImpulse)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BioPlasmaPainter oldDelegate) =>
      oldDelegate.program != program ||
      oldDelegate.timeSec != timeSec ||
      oldDelegate.breathPhase != breathPhase ||
      oldDelegate.coherence != coherence ||
      oldDelegate.pulseImpulse != pulseImpulse;
}
