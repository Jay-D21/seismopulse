import 'dart:math' as math;
import 'dart:typed_data';

import 'biquad_filter.dart';
import 'fft_analyzer.dart';
import 'hrv_metrics.dart';
import 'peak_detector.dart';

class RoiRgb {
  const RoiRgb({
    required this.red,
    required this.green,
    required this.blue,
  });

  final double red;
  final double green;
  final double blue;
}

class PpgSnapshot {
  const PpgSnapshot({
    required this.metrics,
    required this.fingerDetected,
    required this.waveform,
    this.respWaveform = const [],
    required this.peakOffsets,
    required this.redIntensity,
    required this.elapsedSeconds,
    required this.latestBeatTimestampMs,
  });

  static const empty = PpgSnapshot(
    metrics: HrvMetrics.empty,
    fingerDetected: false,
    waveform: [],
    respWaveform: [],
    peakOffsets: [],
    redIntensity: 0,
    elapsedSeconds: 0,
    latestBeatTimestampMs: 0,
  );

  final HrvMetrics metrics;
  final bool fingerDetected;
  final List<double> waveform;
  final List<double> respWaveform;
  final List<int> peakOffsets;
  final double redIntensity;
  final double elapsedSeconds;
  final int latestBeatTimestampMs;
}

/// Real-time 30 Hz Optical Camera Photoplethysmography (PPG) DSP processor.
class PpgProcessor {
  PpgProcessor({this.targetSampleRate = 30.0})
      : _ppgBandpass = ButterworthBandpass(
          sampleRate: targetSampleRate,
          lowCutHz: 0.65,
          highCutHz: 4.0,
        ),
        _respBandpass = ButterworthBandpass(
          sampleRate: targetSampleRate,
          lowCutHz: 0.10,
          highCutHz: 0.50,
        );

  final double targetSampleRate;
  final ButterworthBandpass _ppgBandpass;
  final ButterworthBandpass _respBandpass;

  static const int _maxHistorySamples = 1800; // 60 seconds at 30 Hz
  static const int _displayWindowSamples = 180; // 6 seconds visible trace

  final List<double> _filteredWave = <double>[];
  final List<double> _respWave = <double>[];
  final List<double> _validIbis = <double>[];

  double _dcGreen = 0.0;
  double _dcRed = 0.0;
  bool _fingerDetected = false;
  double _lastRed = 0.0;

  int? _firstRawUs;
  int? _lastRawUs;
  double _lastRawG = 0.0;
  double _lastRawR = 0.0;
  double _nextGridSec = 0.0;
  int _totalSamples = 0;

  int _lastReportedBeatCount = 0;
  int _latestBeatTimestampMs = 0;
  HrvMetrics _latestMetrics = HrvMetrics.empty;
  List<int> _latestPeakOffsets = const [];

  void reset() {
    _ppgBandpass.reset();
    _respBandpass.reset();
    _filteredWave.clear();
    _respWave.clear();
    _validIbis.clear();
    _dcGreen = 0.0;
    _dcRed = 0.0;
    _fingerDetected = false;
    _lastRed = 0.0;
    _firstRawUs = null;
    _lastRawUs = null;
    _nextGridSec = 0.0;
    _totalSamples = 0;
    _lastReportedBeatCount = 0;
    _latestBeatTimestampMs = 0;
    _latestMetrics = HrvMetrics.empty;
    _latestPeakOffsets = const [];
  }

  /// Extracts mean RGB values from the center 40% x 40% ROI of a YUV420 frame
  /// (standard Android CameraX format) with strided sampling for < 1 ms CPU cost.
  static RoiRgb extractCenterRoiFromYuv420({
    required int width,
    required int height,
    required Uint8List yBytes,
    required Uint8List uBytes,
    required Uint8List vBytes,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
  }) {
    final startX = (width * 0.30).round();
    final endX = (width * 0.70).round();
    final startY = (height * 0.30).round();
    final endY = (height * 0.70).round();
    const step = 4;

    var rSum = 0.0;
    var gSum = 0.0;
    var bSum = 0.0;
    var count = 0;

    for (var y = startY; y < endY; y += step) {
      final uvRow = (y >> 1) * uvRowStride;
      final yRow = y * yRowStride;
      for (var x = startX; x < endX; x += step) {
        final yIdx = yRow + x;
        final uvIdx = uvRow + (x >> 1) * uvPixelStride;
        if (yIdx >= yBytes.length ||
            uvIdx >= uBytes.length ||
            uvIdx >= vBytes.length) {
          continue;
        }
        final yp = yBytes[yIdx].toDouble();
        final up = uBytes[uvIdx].toDouble() - 128.0;
        final vp = vBytes[uvIdx].toDouble() - 128.0;

        final r = (yp + 1.402 * vp).clamp(0.0, 255.0);
        final g = (yp - 0.344136 * up - 0.714136 * vp).clamp(0.0, 255.0);
        final b = (yp + 1.772 * up).clamp(0.0, 255.0);

        rSum += r;
        gSum += g;
        bSum += b;
        count++;
      }
    }

    if (count == 0) return const RoiRgb(red: 0, green: 0, blue: 0);
    return RoiRgb(red: rSum / count, green: gSum / count, blue: bSum / count);
  }

  /// Extracts mean RGB values from the center 40% x 40% ROI of a BGRA8888 frame
  /// (standard iOS AVFoundation format).
  static RoiRgb extractCenterRoiFromBgra8888({
    required int width,
    required int height,
    required Uint8List bytes,
    required int bytesPerRow,
  }) {
    final startX = (width * 0.30).round();
    final endX = (width * 0.70).round();
    final startY = (height * 0.30).round();
    final endY = (height * 0.70).round();
    const step = 4;

    var rSum = 0.0;
    var gSum = 0.0;
    var bSum = 0.0;
    var count = 0;

    for (var y = startY; y < endY; y += step) {
      final rowOffset = y * bytesPerRow;
      for (var x = startX; x < endX; x += step) {
        final idx = rowOffset + x * 4;
        if (idx + 2 >= bytes.length) continue;
        bSum += bytes[idx];
        gSum += bytes[idx + 1];
        rSum += bytes[idx + 2];
        count++;
      }
    }

    if (count == 0) return const RoiRgb(red: 0, green: 0, blue: 0);
    return RoiRgb(red: rSum / count, green: gSum / count, blue: bSum / count);
  }

  void addRgbSample({
    required double red,
    required double green,
    required double blue,
    required int timestampUs,
    int? wallClockMs,
  }) {
    if (!red.isFinite || !green.isFinite || !blue.isFinite) return;

    _lastRed = red;
    // Torch-illuminated fingertip exhibits strong red transmittance & blue absorption
    final isFingerPresent =
        red > 95.0 && red > blue * 1.35 && (red - green) > 12.0;

    if (!isFingerPresent) {
      _fingerDetected = false;
      return;
    }

    if (!_fingerDetected) {
      // If finger was off for > 0.5s, clear prior pulse history so stale beats
      // never blend into the newly placed fingertip measurement.
      if (_lastRawUs != null && (timestampUs - _lastRawUs!).abs() > 500000) {
        _ppgBandpass.reset();
        _respBandpass.reset();
        _filteredWave.clear();
        _respWave.clear();
        _validIbis.clear();
        _totalSamples = 0;
        _lastReportedBeatCount = 0;
        _latestMetrics = HrvMetrics.empty;
        _latestPeakOffsets = const [];
      }
      _fingerDetected = true;
      _dcGreen = green;
      _dcRed = red;
      _firstRawUs = timestampUs;
      _lastRawUs = timestampUs;
      _lastRawR = red;
      _lastRawG = green;
      _nextGridSec = 0.0;
      _ingestUniformSample(red, green, wallClockMs);
      return;
    }

    final prevUs = _lastRawUs!;
    if (timestampUs <= prevUs) return;

    if (timestampUs - prevUs > 400000) {
      _lastRawUs = timestampUs;
      _lastRawR = red;
      _lastRawG = green;
      _nextGridSec = (timestampUs - _firstRawUs!) / 1e6;
      return;
    }

    final tPrevSec = (prevUs - _firstRawUs!) / 1e6;
    final tCurrSec = (timestampUs - _firstRawUs!) / 1e6;
    final dtGrid = 1.0 / targetSampleRate;

    while (_nextGridSec <= tCurrSec + 1e-7) {
      final span = tCurrSec - tPrevSec;
      final alpha = span > 1e-9 ? ((_nextGridSec - tPrevSec) / span).clamp(0.0, 1.0) : 1.0;
      final ir = _lastRawR + (red - _lastRawR) * alpha;
      final ig = _lastRawG + (green - _lastRawG) * alpha;
      _ingestUniformSample(ir, ig, wallClockMs);
      _nextGridSec += dtGrid;
    }

    _lastRawUs = timestampUs;
    _lastRawR = red;
    _lastRawG = green;
  }

  void _ingestUniformSample(double red, double green, int? wallClockMs) {
    _totalSamples++;
    _dcGreen = _dcGreen == 0 ? green : _dcGreen * 0.96 + green * 0.04;
    _dcRed = _dcRed == 0 ? red : _dcRed * 0.96 + red * 0.04;

    // Prefer green channel if non-saturated (green > 8), else fall back to red
    final useGreen = green > 8.0 && green < 248.0;
    final channel = useGreen ? green : red;
    final dc = math.max(1.0, useGreen ? _dcGreen : _dcRed);

    // Inverted normalized optical absorption so arterial systolic surge points UPWARD
    final acNormalized = -((channel - dc) / dc);
    final cardiac = _ppgBandpass.process(acNormalized);
    final resp = _respBandpass.process(acNormalized);

    _filteredWave.add(cardiac);
    _respWave.add(resp);

    if (_filteredWave.length > _maxHistorySamples) {
      _filteredWave.removeAt(0);
      _respWave.removeAt(0);
    }

    if (_totalSamples >= 90 && _totalSamples % 5 == 0) {
      _recomputeMetrics(wallClockMs ?? DateTime.now().millisecondsSinceEpoch);
    }
  }

  void _recomputeMetrics(int nowMs) {
    final skip = _totalSamples < 150 ? math.min(45, _filteredWave.length ~/ 3) : 0;
    final signal = skip > 0 ? _filteredWave.sublist(skip) : _filteredWave;
    if (signal.length < 60) return;

    final minDist = (0.33 * targetSampleRate).round(); // Up to ~180 BPM
    final peaks = PeakDetector.detect(
      signal: signal,
      minDistanceSamples: minDist,
      thresholdStdMultiplier: 0.45,
      windowSamples: 60,
      minAbsoluteAmplitude: 0.0005,
    );

    final ibis = PeakDetector.extractValidIbis(
      peaks: peaks,
      sampleRate: targetSampleRate,
    );
    _validIbis
      ..clear()
      ..addAll(ibis);

    final fftSlice = signal.length > 360 ? signal.sublist(signal.length - 360) : signal;
    final ppgFft = FftAnalyzer.dominantFrequency(
      samples: fftSlice,
      sampleRate: targetSampleRate,
      minHz: 0.65,
      maxHz: 3.0,
      minFftSize: 512,
    );
    final spectralBpm =
        (ppgFft.snr > 1.5 && ppgFft.peakPower > 1e-9)
            ? ppgFft.frequencyHz * 60.0
            : null;

    var respBrpm = 0.0;
    if (_respWave.length >= 240) {
      final respSlice = _respWave.length > 600
          ? _respWave.sublist(_respWave.length - 600)
          : _respWave;
      final respFft = FftAnalyzer.dominantFrequency(
        samples: respSlice,
        sampleRate: targetSampleRate,
        minHz: 0.10,
        maxHz: 0.50,
        minFftSize: 1024,
      );
      if (respFft.snr > 1.7) {
        respBrpm = (respFft.frequencyHz * 60.0).clamp(6.0, 30.0);
      }
    }

    final snrScore = ppgFft.peakPower > 1e-9
        ? ((ppgFft.snr - 1.3) / 6.0).clamp(0.0, 1.0) * 65.0
        : 0.0;
    final beatScore = ibis.length >= 4 ? 35.0 : (ibis.length * 8.5);
    final sqi = _fingerDetected
        ? (snrScore + beatScore).clamp(0.0, 100.0)
        : 0.0;

    _latestMetrics = HrvCalculator.compute(
      ibisMs: ibis,
      spectralBpmOverride: spectralBpm,
      respRateBrpm: respBrpm,
      sqiPct: sqi,
    );

    if (peaks.length > _lastReportedBeatCount) {
      _lastReportedBeatCount = peaks.length;
      _latestBeatTimestampMs = nowMs;
    }

    final dispStart = math.max(0, _filteredWave.length - _displayWindowSamples);
    final mapped = <int>[];
    for (final p in peaks) {
      final rawIdx = p.sampleIndex + skip;
      if (rawIdx >= dispStart) {
        mapped.add(rawIdx - dispStart);
      }
    }
    _latestPeakOffsets = mapped;
  }

  List<double> get latestIbis => List<double>.unmodifiable(_validIbis);

  PpgSnapshot snapshot() {
    final waveSlice = _filteredWave.length > _displayWindowSamples
        ? _filteredWave.sublist(_filteredWave.length - _displayWindowSamples)
        : List<double>.from(_filteredWave);
    final respSlice = _respWave.length > _displayWindowSamples
        ? _respWave.sublist(_respWave.length - _displayWindowSamples)
        : List<double>.from(_respWave);

    return PpgSnapshot(
      metrics: _latestMetrics,
      fingerDetected: _fingerDetected,
      waveform: waveSlice,
      respWaveform: respSlice,
      peakOffsets: _latestPeakOffsets,
      redIntensity: _lastRed,
      elapsedSeconds: _totalSamples / targetSampleRate,
      latestBeatTimestampMs: _latestBeatTimestampMs,
    );
  }
}
