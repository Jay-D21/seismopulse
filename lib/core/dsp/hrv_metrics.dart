import 'dart:math' as math;
import 'fft_analyzer.dart';

class HrvMetrics {
  const HrvMetrics({
    required this.bpm,
    required this.meanIbiMs,
    required this.rmssdMs,
    required this.sdnnMs,
    required this.pnn50Pct,
    required this.lfPower,
    required this.hfPower,
    required this.lfHfRatio,
    required this.coherenceScore,
    required this.respRateBrpm,
    required this.sqiPct,
    required this.validBeatCount,
  });

  static const empty = HrvMetrics(
    bpm: 0,
    meanIbiMs: 0,
    rmssdMs: 0,
    sdnnMs: 0,
    pnn50Pct: 0,
    lfPower: 0,
    hfPower: 0,
    lfHfRatio: 1.0,
    coherenceScore: 0,
    respRateBrpm: 0,
    sqiPct: 0,
    validBeatCount: 0,
  );

  final double bpm;
  final double meanIbiMs;
  final double rmssdMs;
  final double sdnnMs;
  final double pnn50Pct;
  final double lfPower;
  final double hfPower;
  final double lfHfRatio;
  final double coherenceScore;
  final double respRateBrpm;
  final double sqiPct;
  final int validBeatCount;

  String get autonomicStateLabel {
    if (validBeatCount < 4) return 'Acquiring';
    if (rmssdMs >= 55 && lfHfRatio < 1.5) return 'Deep Recovery';
    if (rmssdMs >= 32 && lfHfRatio <= 2.2) return 'Balanced';
    if (lfHfRatio > 2.5 || rmssdMs < 22) return 'Sympathetic Load';
    return 'Steady';
  }
}

class PoincareMetrics {
  const PoincareMetrics({
    required this.sd1Ms,
    required this.sd2Ms,
    required this.sdRatio,
  });

  static const empty = PoincareMetrics(sd1Ms: 0, sd2Ms: 0, sdRatio: 0);

  final double sd1Ms;
  final double sd2Ms;
  final double sdRatio;
}

class HrvCalculator {
  const HrvCalculator._();

  /// Computes Poincaré short-term (SD1) and long-term (SD2) non-linear HRV
  /// dispersions from an IBI series in milliseconds.
  static PoincareMetrics computePoincare(List<double> ibisMs) {
    if (ibisMs.length < 2) return PoincareMetrics.empty;

    var sum = 0.0;
    for (final v in ibisMs) {
      sum += v;
    }
    final mean = sum / ibisMs.length;

    var sq = 0.0;
    for (final v in ibisMs) {
      final d = v - mean;
      sq += d * d;
    }
    final sdnn = math.sqrt(sq / (ibisMs.length - 1));

    var diffSqSum = 0.0;
    final diffs = ibisMs.length - 1;
    for (var i = 1; i < ibisMs.length; i++) {
      final diff = ibisMs[i] - ibisMs[i - 1];
      diffSqSum += diff * diff;
    }
    final rmssd = math.sqrt(diffSqSum / diffs);

    final sd1 = rmssd / math.sqrt2;
    final sd2Sq = math.max(0.0, 2.0 * sdnn * sdnn - 0.5 * rmssd * rmssd);
    final sd2 = math.sqrt(sd2Sq);
    final ratio = sd2 > 1e-6 ? sd1 / sd2 : 0.0;

    return PoincareMetrics(sd1Ms: sd1, sd2Ms: sd2, sdRatio: ratio);
  }

  static HrvMetrics compute({
    required List<double> ibisMs,
    double? spectralBpmOverride,
    double respRateBrpm = 0.0,
    double sqiPct = 0.0,
  }) {
    if (ibisMs.isEmpty) {
      final fallbackBpm = (spectralBpmOverride != null &&
              spectralBpmOverride >= 38 &&
              spectralBpmOverride <= 200)
          ? spectralBpmOverride
          : 0.0;
      return HrvMetrics(
        bpm: fallbackBpm,
        meanIbiMs: fallbackBpm > 0 ? 60000.0 / fallbackBpm : 0.0,
        rmssdMs: 0,
        sdnnMs: 0,
        pnn50Pct: 0,
        lfPower: 0,
        hfPower: 0,
        lfHfRatio: 1.0,
        coherenceScore: 0,
        respRateBrpm: respRateBrpm,
        sqiPct: sqiPct,
        validBeatCount: 0,
      );
    }

    var sum = 0.0;
    for (final v in ibisMs) {
      sum += v;
    }
    final meanIbi = sum / ibisMs.length;
    var bpm = meanIbi > 0 ? 60000.0 / meanIbi : 0.0;

    // If spectral BPM is available and peak-derived BPM disagrees drastically on noisy early buffers,
    // blend smoothly only when < 6 valid IBIs exist.
    if (spectralBpmOverride != null &&
        spectralBpmOverride >= 40 &&
        spectralBpmOverride <= 190 &&
        ibisMs.length < 5) {
      bpm = spectralBpmOverride;
    }

    var sdnn = 0.0;
    if (ibisMs.length >= 2) {
      var sq = 0.0;
      for (final v in ibisMs) {
        final d = v - meanIbi;
        sq += d * d;
      }
      sdnn = math.sqrt(sq / (ibisMs.length - 1));
    }

    var rmssd = 0.0;
    var pnn50 = 0.0;
    if (ibisMs.length >= 2) {
      var diffSqSum = 0.0;
      var nn50Count = 0;
      final diffs = ibisMs.length - 1;
      for (var i = 1; i < ibisMs.length; i++) {
        final diff = ibisMs[i] - ibisMs[i - 1];
        diffSqSum += diff * diff;
        if (diff.abs() > 50.0) {
          nn50Count++;
        }
      }
      rmssd = math.sqrt(diffSqSum / diffs);
      pnn50 = (nn50Count / diffs) * 100.0;
    }

    final spectral = FftAnalyzer.computeHrvSpectrum(ibisMs);

    return HrvMetrics(
      bpm: bpm.clamp(35.0, 220.0),
      meanIbiMs: meanIbi,
      rmssdMs: rmssd,
      sdnnMs: sdnn,
      pnn50Pct: pnn50,
      lfPower: spectral.lfPower,
      hfPower: spectral.hfPower,
      lfHfRatio: spectral.lfHfRatio,
      coherenceScore: spectral.coherenceScore,
      respRateBrpm: respRateBrpm,
      sqiPct: sqiPct.clamp(0.0, 100.0),
      validBeatCount: ibisMs.length + 1,
    );
  }
}
