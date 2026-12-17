import 'dart:math' as math;

/// Direct Form II Transposed second-order IIR biquad filter.
class BiquadFilter {
  BiquadFilter({
    required this.b0,
    required this.b1,
    required this.b2,
    required this.a1,
    required this.a2,
  });

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  double _z1 = 0.0;
  double _z2 = 0.0;

  /// Creates a 2nd-order Butterworth low-pass biquad using RBJ audio EQ formulas.
  factory BiquadFilter.lowPass({
    required double sampleRate,
    required double cutoffHz,
    double q = 0.7071067811865476,
  }) {
    final safeFc = cutoffHz.clamp(0.01, sampleRate * 0.49);
    final w0 = 2.0 * math.pi * safeFc / sampleRate;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha = sinW0 / (2.0 * q);
    final a0 = 1.0 + alpha;

    return BiquadFilter(
      b0: ((1.0 - cosW0) * 0.5) / a0,
      b1: (1.0 - cosW0) / a0,
      b2: ((1.0 - cosW0) * 0.5) / a0,
      a1: (-2.0 * cosW0) / a0,
      a2: (1.0 - alpha) / a0,
    );
  }

  /// Creates a 2nd-order Butterworth high-pass biquad.
  factory BiquadFilter.highPass({
    required double sampleRate,
    required double cutoffHz,
    double q = 0.7071067811865476,
  }) {
    final safeFc = cutoffHz.clamp(0.01, sampleRate * 0.49);
    final w0 = 2.0 * math.pi * safeFc / sampleRate;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final alpha = sinW0 / (2.0 * q);
    final a0 = 1.0 + alpha;

    return BiquadFilter(
      b0: ((1.0 + cosW0) * 0.5) / a0,
      b1: -(1.0 + cosW0) / a0,
      b2: ((1.0 + cosW0) * 0.5) / a0,
      a1: (-2.0 * cosW0) / a0,
      a2: (1.0 - alpha) / a0,
    );
  }

  double process(double x) {
    if (!x.isFinite) return 0.0;
    final y = b0 * x + _z1;
    _z1 = b1 * x - a1 * y + _z2;
    _z2 = b2 * x - a2 * y;
    return y;
  }

  void reset() {
    _z1 = 0.0;
    _z2 = 0.0;
  }
}

/// 4th-order maximally flat Butterworth bandpass filter formed by cascading
/// two 2nd-order high-pass stages and two 2nd-order low-pass stages.
class ButterworthBandpass {
  ButterworthBandpass({
    required double sampleRate,
    required double lowCutHz,
    required double highCutHz,
  })  : _hp1 = BiquadFilter.highPass(
          sampleRate: sampleRate,
          cutoffHz: lowCutHz,
          q: _qStage1,
        ),
        _hp2 = BiquadFilter.highPass(
          sampleRate: sampleRate,
          cutoffHz: lowCutHz,
          q: _qStage2,
        ),
        _lp1 = BiquadFilter.lowPass(
          sampleRate: sampleRate,
          cutoffHz: highCutHz,
          q: _qStage1,
        ),
        _lp2 = BiquadFilter.lowPass(
          sampleRate: sampleRate,
          cutoffHz: highCutHz,
          q: _qStage2,
        );

  // 4th-order Butterworth pole Q factors: 1 / (2 * cos(pi/8)) and 1 / (2 * cos(3pi/8))
  static const double _qStage1 = 0.541196100146197;
  static const double _qStage2 = 1.3065629648763766;

  final BiquadFilter _hp1;
  final BiquadFilter _hp2;
  final BiquadFilter _lp1;
  final BiquadFilter _lp2;

  double process(double x) {
    var y = _hp1.process(x);
    y = _hp2.process(y);
    y = _lp1.process(y);
    return _lp2.process(y);
  }

  List<double> processList(List<double> input) {
    return List<double>.generate(input.length, (i) => process(input[i]));
  }

  void reset() {
    _hp1.reset();
    _hp2.reset();
    _lp1.reset();
    _lp2.reset();
  }
}
