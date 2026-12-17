import 'dart:math' as math;
import 'package:fftea/fftea.dart';

class FftPeakResult {
  const FftPeakResult({
    required this.frequencyHz,
    required this.peakPower,
    required this.snr,
    required this.binsHz,
    required this.powers,
  });

  final double frequencyHz;
  final double peakPower;
  final double snr;
  final List<double> binsHz;
  final List<double> powers;
}

class HrvSpectralResult {
  const HrvSpectralResult({
    required this.vlfPower,
    required this.lfPower,
    required this.hfPower,
    required this.lfHfRatio,
    required this.coherenceScore,
    required this.dominantFreqHz,
  });

  final double vlfPower;
  final double lfPower;
  final double hfPower;
  final double lfHfRatio;
  final double coherenceScore;
  final double dominantFreqHz;
}

class FftAnalyzer {
  const FftAnalyzer._();

  static int _nextPowerOfTwo(int n) {
    var p = 1;
    while (p < n) {
      p <<= 1;
    }
    return p;
  }

  /// Computes a Hann-windowed real FFT spectrum and locates the dominant
  /// interpolated peak within [minHz, maxHz].
  static FftPeakResult dominantFrequency({
    required List<double> samples,
    required double sampleRate,
    required double minHz,
    required double maxHz,
    int minFftSize = 512,
  }) {
    if (samples.length < 16 || sampleRate <= 0) {
      return const FftPeakResult(
        frequencyHz: 0,
        peakPower: 0,
        snr: 0,
        binsHz: [],
        powers: [],
      );
    }

    final n = samples.length;
    var mean = 0.0;
    for (final v in samples) {
      mean += v;
    }
    mean /= n;

    final fftSize = math.max(minFftSize, _nextPowerOfTwo(n));
    final padded = List<double>.filled(fftSize, 0.0);
    for (var i = 0; i < n; i++) {
      final hann = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (n - 1)));
      padded[i] = (samples[i] - mean) * hann;
    }

    final fft = FFT(fftSize);
    final freq = fft.realFft(padded);
    final mags = freq.discardConjugates().magnitudes();

    final binResolution = sampleRate / fftSize;
    final startBin = math.max(1, (minHz / binResolution).floor());
    final endBin = math.min(mags.length - 2, (maxHz / binResolution).ceil());

    if (endBin <= startBin) {
      return const FftPeakResult(
        frequencyHz: 0,
        peakPower: 0,
        snr: 0,
        binsHz: [],
        powers: [],
      );
    }

    var bestBin = startBin;
    var bestPow = -1.0;
    var totalPow = 0.0;
    final binsHz = <double>[];
    final powers = <double>[];

    for (var k = startBin; k <= endBin; k++) {
      final p = mags[k] * mags[k];
      binsHz.add(k * binResolution);
      powers.add(p);
      totalPow += p;
      if (p > bestPow) {
        bestPow = p;
        bestBin = k;
      }
    }

    if (bestPow <= 1e-12) {
      return FftPeakResult(
        frequencyHz: 0,
        peakPower: 0,
        snr: 0,
        binsHz: binsHz,
        powers: powers,
      );
    }

    // Parabolic interpolation around bestBin for sub-bin frequency precision
    var refinedBin = bestBin.toDouble();
    if (bestBin > 1 && bestBin < mags.length - 1) {
      final y0 = mags[bestBin - 1] * mags[bestBin - 1];
      final y1 = mags[bestBin] * mags[bestBin];
      final y2 = mags[bestBin + 1] * mags[bestBin + 1];
      final denom = y0 - 2.0 * y1 + y2;
      if (denom.abs() > 1e-12) {
        final delta = (0.5 * (y0 - y2) / denom).clamp(-0.5, 0.5);
        refinedBin += delta;
      }
    }

    final binCount = endBin - startBin + 1;
    final avgNoisePow = binCount > 1
        ? math.max(1e-12, (totalPow - bestPow) / (binCount - 1))
        : 1e-12;
    final snr = bestPow / avgNoisePow;

    return FftPeakResult(
      frequencyHz: refinedBin * binResolution,
      peakPower: bestPow,
      snr: snr,
      binsHz: binsHz,
      powers: powers,
    );
  }

  /// Computes VLF / LF / HF autonomic spectral power and Cardiac Coherence
  /// from an Inter-Beat Interval (IBI) series in milliseconds.
  static HrvSpectralResult computeHrvSpectrum(List<double> ibisMs) {
    if (ibisMs.length < 12) {
      return const HrvSpectralResult(
        vlfPower: 0,
        lfPower: 0,
        hfPower: 0,
        lfHfRatio: 1.0,
        coherenceScore: 0.0,
        dominantFreqHz: 0.0,
      );
    }

    // Build cumulative beat-time axis in seconds
    final timesSec = <double>[0.0];
    for (final ibi in ibisMs) {
      timesSec.add(timesSec.last + ibi / 1000.0);
    }
    final totalSec = timesSec.last;
    if (totalSec < 8.0) {
      return const HrvSpectralResult(
        vlfPower: 0,
        lfPower: 0,
        hfPower: 0,
        lfHfRatio: 1.0,
        coherenceScore: 0.0,
        dominantFreqHz: 0.0,
      );
    }

    // Uniform 4 Hz interpolation of IBI tachogram
    const fs = 4.0;
    final numSamples = (totalSec * fs).floor();
    final uniform = List<double>.filled(numSamples, 0.0);
    var seg = 0;
    for (var i = 0; i < numSamples; i++) {
      final t = i / fs;
      while (seg < ibisMs.length - 1 && timesSec[seg + 1] < t) {
        seg++;
      }
      final t0 = timesSec[seg];
      final t1 = timesSec[seg + 1];
      final v0 = ibisMs[seg];
      final v1 = ibisMs[math.min(seg + 1, ibisMs.length - 1)];
      final frac = (t1 - t0) > 1e-6 ? ((t - t0) / (t1 - t0)).clamp(0.0, 1.0) : 0.0;
      uniform[i] = v0 + (v1 - v0) * frac;
    }

    var mean = 0.0;
    for (final v in uniform) {
      mean += v;
    }
    mean /= uniform.length;

    final fftSize = math.max(256, _nextPowerOfTwo(uniform.length));
    final padded = List<double>.filled(fftSize, 0.0);
    for (var i = 0; i < uniform.length; i++) {
      final hann = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (uniform.length - 1)));
      padded[i] = (uniform[i] - mean) * hann;
    }

    final fft = FFT(fftSize);
    final mags = fft.realFft(padded).discardConjugates().magnitudes();
    final df = fs / fftSize;

    var vlf = 0.0;
    var lf = 0.0;
    var hf = 0.0;
    var totalBand = 0.0;

    var cohPeakBin = -1;
    var cohPeakPow = -1.0;

    final powers = List<double>.generate(mags.length, (k) => (mags[k] * mags[k]) / fftSize);

    for (var k = 1; k < powers.length; k++) {
      final f = k * df;
      final p = powers[k];
      if (f >= 0.003 && f < 0.04) {
        vlf += p;
      } else if (f >= 0.04 && f < 0.15) {
        lf += p;
      } else if (f >= 0.15 && f <= 0.40) {
        hf += p;
      }

      if (f >= 0.04 && f <= 0.40) {
        totalBand += p;
      }
      if (f >= 0.04 && f <= 0.26 && p > cohPeakPow) {
        cohPeakPow = p;
        cohPeakBin = k;
      }
    }

    var peakWindowPower = 0.0;
    if (cohPeakBin > 0) {
      final peakHz = cohPeakBin * df;
      for (var k = 1; k < powers.length; k++) {
        final f = k * df;
        if ((f - peakHz).abs() <= 0.015) {
          peakWindowPower += powers[k];
        }
      }
    }

    final coherence = totalBand > 1e-9
        ? (peakWindowPower / totalBand).clamp(0.0, 1.0)
        : 0.0;
    final ratio = hf > 1e-9 ? (lf / hf).clamp(0.05, 15.0) : 1.0;

    return HrvSpectralResult(
      vlfPower: vlf,
      lfPower: lf,
      hfPower: hf,
      lfHfRatio: ratio,
      coherenceScore: coherence,
      dominantFreqHz: cohPeakBin > 0 ? cohPeakBin * df : 0.0,
    );
  }
}
