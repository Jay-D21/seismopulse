import 'dart:math' as math;

class DetectedPeak {
  const DetectedPeak({
    required this.sampleIndex,
    required this.refinedIndex,
    required this.amplitude,
  });

  final int sampleIndex;
  final double refinedIndex;
  final double amplitude;
}

class PeakDetector {
  const PeakDetector._();

  /// Detects local maxima exceeding an adaptive sliding-window threshold
  /// with physiological refractory spacing and parabolic sub-sample refinement.
  static List<DetectedPeak> detect({
    required List<double> signal,
    required int minDistanceSamples,
    double thresholdStdMultiplier = 0.85,
    int windowSamples = 150,
    double minAbsoluteAmplitude = 1e-5,
  }) {
    if (signal.length < 5) return const [];

    final peaks = <DetectedPeak>[];
    var lastPeakIndex = -minDistanceSamples;

    for (var i = 1; i < signal.length - 1; i++) {
      final y0 = signal[i - 1];
      final y1 = signal[i];
      final y2 = signal[i + 1];

      if (y1 <= y0 || y1 < y2 || y1 < minAbsoluteAmplitude) {
        continue;
      }

      if (i - lastPeakIndex < minDistanceSamples) {
        continue;
      }

      final start = math.max(0, i - windowSamples ~/ 2);
      final end = math.min(signal.length, i + windowSamples ~/ 2);
      final count = end - start;
      if (count < 4) continue;

      var sum = 0.0;
      for (var k = start; k < end; k++) {
        sum += signal[k];
      }
      final mean = sum / count;

      var sqSum = 0.0;
      for (var k = start; k < end; k++) {
        final d = signal[k] - mean;
        sqSum += d * d;
      }
      final std = math.sqrt(sqSum / count);
      final threshold = mean + thresholdStdMultiplier * std;

      if (y1 < threshold) continue;

      // Parabolic interpolation for sub-sample precision
      final denom = y0 - 2.0 * y1 + y2;
      var delta = 0.0;
      if (denom.abs() > 1e-12) {
        delta = (0.5 * (y0 - y2) / denom).clamp(-0.5, 0.5);
      }

      peaks.add(
        DetectedPeak(
          sampleIndex: i,
          refinedIndex: i + delta,
          amplitude: y1,
        ),
      );
      lastPeakIndex = i;
    }

    return peaks;
  }

  /// Converts detected peak locations into filtered Inter-Beat Intervals (ms),
  /// discarding non-physiological intervals and >28% ectopic/artifact jumps.
  static List<double> extractValidIbis({
    required List<DetectedPeak> peaks,
    required double sampleRate,
    double minIbiMs = 310.0,
    double maxIbiMs = 1750.0,
  }) {
    if (peaks.length < 2 || sampleRate <= 0) return const [];

    final rawIbis = <double>[];
    for (var i = 1; i < peaks.length; i++) {
      final dtSec = (peaks[i].refinedIndex - peaks[i - 1].refinedIndex) / sampleRate;
      final ibiMs = dtSec * 1000.0;
      if (ibiMs >= minIbiMs && ibiMs <= maxIbiMs) {
        rawIbis.add(ibiMs);
      }
    }
    if (rawIbis.length < 3) return rawIbis;

    final filtered = <double>[];
    for (var i = 0; i < rawIbis.length; i++) {
      final start = math.max(0, i - 2);
      final end = math.min(rawIbis.length, i + 3);
      final window = rawIbis.sublist(start, end)..sort();
      final median = window[window.length ~/ 2];
      final current = rawIbis[i];
      if ((current - median).abs() <= median * 0.28) {
        filtered.add(current);
      }
    }
    return filtered;
  }
}
