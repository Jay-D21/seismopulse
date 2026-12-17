import 'dart:collection';
import 'dart:math' as math;

import 'biquad_filter.dart';
import 'fft_analyzer.dart';
import 'hrv_metrics.dart';
import 'peak_detector.dart';

enum PlacementQuality {
  waiting,
  tilted,
  motionArtifact,
  good,
}

class ScgSnapshot {
  const ScgSnapshot({
    required this.metrics,
    required this.placement,
    required this.waveform,
    required this.respWaveform,
    required this.peakOffsets,
    required this.elapsedSeconds,
    required this.sampleCount,
    required this.latestBeatTimestampMs,
  });

  static const empty = ScgSnapshot(
    metrics: HrvMetrics.empty,
    placement: PlacementQuality.waiting,
    waveform: [],
    respWaveform: [],
    peakOffsets: [],
    elapsedSeconds: 0,
    sampleCount: 0,
    latestBeatTimestampMs: 0,
  );

  final HrvMetrics metrics;
  final PlacementQuality placement;
  final List<double> waveform;
  final List<double> respWaveform;
  final List<int> peakOffsets;
  final double elapsedSeconds;
  final int sampleCount;
  final int latestBeatTimestampMs;
}

/// Real-time 100 Hz Smartphone Seismocardiography (SCG) DSP processor.
///
/// Resamples irregular MEMS accelerometer callbacks onto a uniform 100 Hz grid,
/// checks supine chest placement & motion artifacts, isolates 1-20 Hz cardiac
/// micro-vibrations + 0.1-0.55 Hz thoracic respiration, and computes BPM, HRV,
/// Respiratory Rate, and Signal Quality Index (SQI).
class ScgProcessor {
  ScgProcessor({this.targetSampleRate = 100.0})
      : _cardiacBandpass = ButterworthBandpass(
          sampleRate: targetSampleRate,
          lowCutHz: 1.0,
          highCutHz: 20.0,
        ),
        _respBandpass = ButterworthBandpass(
          sampleRate: targetSampleRate,
          lowCutHz: 0.10,
          highCutHz: 0.55,
        );

  final double targetSampleRate;

  final ButterworthBandpass _cardiacBandpass;
  final ButterworthBandpass _respBandpass;

  static const int _maxHistorySamples = 3000; // 30 seconds at 100 Hz
  static const int _displayWindowSamples = 350; // 3.5 seconds visible trace
  static const int _energySmoothSamples = 14; // 140 ms Shannon energy window

  final List<double> _cardiacWave = <double>[];
  final List<double> _energyEnvelope = <double>[];
  final List<double> _respWave = <double>[];
  final List<double> _validIbis = <double>[];
  final Queue<double> _energyBox = Queue<double>();

  double _energyBoxSum = 0.0;
  double _dcZ = 9.80665;

  int? _firstRawUs;
  int? _lastRawUs;
  double _lastRawX = 0.0;
  double _lastRawY = 0.0;
  double _lastRawZ = 9.80665;
  double _nextGridSec = 0.0;

  PlacementQuality _placement = PlacementQuality.waiting;
  int _motionPenaltyFrames = 0;
  int _totalSamples = 0;
  int _latestBeatTimestampMs = 0;
  int _lastReportedBeatCount = 0;
  HrvMetrics _latestMetrics = HrvMetrics.empty;
  List<int> _latestPeakOffsets = const [];

  void reset() {
    _cardiacBandpass.reset();
    _respBandpass.reset();
    _cardiacWave.clear();
    _energyEnvelope.clear();
    _respWave.clear();
    _validIbis.clear();
    _energyBox.clear();
    _energyBoxSum = 0.0;
    _dcZ = 9.80665;
    _firstRawUs = null;
    _lastRawUs = null;
    _nextGridSec = 0.0;
    _placement = PlacementQuality.waiting;
    _motionPenaltyFrames = 0;
    _totalSamples = 0;
    _latestBeatTimestampMs = 0;
    _lastReportedBeatCount = 0;
    _latestMetrics = HrvMetrics.empty;
    _latestPeakOffsets = const [];
  }

  /// Feeds a triaxial accelerometer sample (`m/s^2`) with monotonic timestamp
  /// in microseconds.
  void addSample({
    required double x,
    required double y,
    required double z,
    required int timestampUs,
    int? wallClockMs,
  }) {
    if (!x.isFinite || !y.isFinite || !z.isFinite) return;

    if (_firstRawUs == null) {
      _firstRawUs = timestampUs;
      _lastRawUs = timestampUs;
      _lastRawX = x;
      _lastRawY = y;
      _lastRawZ = z;
      _dcZ = z;
      _nextGridSec = 0.0;
      _ingestUniformSample(x, y, z, wallClockMs);
      return;
    }

    final prevUs = _lastRawUs!;
    if (timestampUs <= prevUs) return;

    // Handle large OS backgrounding gaps without corrupting filter state
    if (timestampUs - prevUs > 350000) {
      _lastRawUs = timestampUs;
      _lastRawX = x;
      _lastRawY = y;
      _lastRawZ = z;
      _nextGridSec = (timestampUs - _firstRawUs!) / 1e6;
      return;
    }

    final tPrevSec = (prevUs - _firstRawUs!) / 1e6;
    final tCurrSec = (timestampUs - _firstRawUs!) / 1e6;
    final dtGrid = 1.0 / targetSampleRate;

    while (_nextGridSec <= tCurrSec + 1e-7) {
      final span = tCurrSec - tPrevSec;
      final alpha = span > 1e-9 ? ((_nextGridSec - tPrevSec) / span).clamp(0.0, 1.0) : 1.0;
      final ix = _lastRawX + (x - _lastRawX) * alpha;
      final iy = _lastRawY + (y - _lastRawY) * alpha;
      final iz = _lastRawZ + (z - _lastRawZ) * alpha;
      _ingestUniformSample(ix, iy, iz, wallClockMs);
      _nextGridSec += dtGrid;
    }

    _lastRawUs = timestampUs;
    _lastRawX = x;
    _lastRawY = y;
    _lastRawZ = z;
  }

  void _ingestUniformSample(double x, double y, double z, int? wallClockMs) {
    _totalSamples++;

    final mag = math.sqrt(x * x + y * y + z * z);
    final flatRatio = mag > 1.0 ? z.abs() / mag : 0.0;
    final gravityError = (mag - 9.80665).abs();

    if (flatRatio < 0.72) {
      _placement = PlacementQuality.tilted;
      _motionPenaltyFrames = math.min(_motionPenaltyFrames + 2, 100);
    } else if (gravityError > 1.45) {
      _placement = PlacementQuality.motionArtifact;
      _motionPenaltyFrames = math.min(_motionPenaltyFrames + 4, 100);
    } else {
      _placement = PlacementQuality.good;
      if (_motionPenaltyFrames > 0) _motionPenaltyFrames--;
    }

    // Track slow DC offset for dynamic Z + small lateral coupling compensation
    _dcZ = _dcZ * 0.992 + z * 0.008;
    final dynamicZ = z - _dcZ;

    // If tilted slightly or motion artifact spiked, clamp spike before IIR so filter doesn't ring
    final clampedDynamic = dynamicZ.clamp(-1.8, 1.8);

    final cardiac = _cardiacBandpass.process(clampedDynamic);
    final resp = _respBandpass.process(clampedDynamic);

    // Squared energy envelope smoothed over 140 ms merges S1 valve bursts cleanly
    final energy = cardiac * cardiac;
    _energyBox.addLast(energy);
    _energyBoxSum += energy;
    if (_energyBox.length > _energySmoothSamples) {
      _energyBoxSum -= _energyBox.removeFirst();
    }
    final smoothedEnergy = math.sqrt(_energyBoxSum / _energyBox.length);

    _cardiacWave.add(cardiac);
    _energyEnvelope.add(smoothedEnergy);
    _respWave.add(resp);

    if (_cardiacWave.length > _maxHistorySamples) {
      _cardiacWave.removeAt(0);
      _energyEnvelope.removeAt(0);
      _respWave.removeAt(0);
    }

    // Recompute biometric DSP telemetry every 100 ms (10 samples) once warm-up passes
    if (_totalSamples >= 250 && _totalSamples % 10 == 0) {
      _recomputeMetrics(wallClockMs ?? DateTime.now().millisecondsSinceEpoch);
    }
  }

  void _recomputeMetrics(int nowMs) {
    // Discard initial 1.5s filter transient when analyzing
    final startOffset = _totalSamples < 400 ? math.min(120, _energyEnvelope.length ~/ 3) : 0;
    final env = startOffset > 0
        ? _energyEnvelope.sublist(startOffset)
        : _energyEnvelope;

    if (env.length < 150) return;

    // 1. Detect cardiac energy peaks with 360 ms refractory period (max ~166 BPM)
    final minDist = (0.36 * targetSampleRate).round();
    final peaks = PeakDetector.detect(
      signal: env,
      minDistanceSamples: minDist,
      thresholdStdMultiplier: 0.55,
      windowSamples: 180,
      minAbsoluteAmplitude: 0.004,
    );

    final ibis = PeakDetector.extractValidIbis(
      peaks: peaks,
      sampleRate: targetSampleRate,
    );
    _validIbis
      ..clear()
      ..addAll(ibis);

    // 2. Spectral confirmation on cardiac energy envelope (0.68 - 2.6 Hz = 41 - 156 BPM)
    final fftWindow = env.length > 1000 ? env.sublist(env.length - 1000) : env;
    final cardiacFft = FftAnalyzer.dominantFrequency(
      samples: fftWindow,
      sampleRate: targetSampleRate,
      minHz: 0.68,
      maxHz: 2.60,
      minFftSize: 1024,
    );
    final spectralBpm =
        (cardiacFft.snr > 1.5 && cardiacFft.peakPower > 1e-9)
            ? cardiacFft.frequencyHz * 60.0
            : null;

    // 3. Respiratory rate via FFT on respiratory band (0.10 - 0.52 Hz = 6 - 31 BrPM)
    var respBrpm = 0.0;
    if (_respWave.length >= 600) {
      final respSlice = _respWave.length > 2000
          ? _respWave.sublist(_respWave.length - 2000)
          : _respWave;
      final respFft = FftAnalyzer.dominantFrequency(
        samples: respSlice,
        sampleRate: targetSampleRate,
        minHz: 0.10,
        maxHz: 0.52,
        minFftSize: 2048,
      );
      if (respFft.snr > 1.8) {
        respBrpm = (respFft.frequencyHz * 60.0).clamp(6.0, 32.0);
      }
    }

    // 4. Signal Quality Index (0 - 100%)
    final snrScore = cardiacFft.peakPower > 1e-9
        ? ((cardiacFft.snr - 1.2) / 6.0).clamp(0.0, 1.0) * 55.0
        : 0.0;
    final stillnessScore = (1.0 - (_motionPenaltyFrames / 60.0)).clamp(0.0, 1.0) * 30.0;
    final beatConsistency = ibis.length >= 3 ? 15.0 : (ibis.length * 5.0);
    var sqi = (snrScore + stillnessScore + beatConsistency).clamp(0.0, 100.0);
    if (_placement == PlacementQuality.tilted) sqi *= 0.25;
    if (_placement == PlacementQuality.motionArtifact) sqi *= 0.45;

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

    // Map peak positions into the display window for oscilloscope markers
    final dispStart = math.max(0, _energyEnvelope.length - _displayWindowSamples);
    final mapped = <int>[];
    for (final p in peaks) {
      final rawIdx = p.sampleIndex + startOffset;
      if (rawIdx >= dispStart) {
        mapped.add(rawIdx - dispStart);
      }
    }
    _latestPeakOffsets = mapped;
  }

  List<double> get latestIbis => List<double>.unmodifiable(_validIbis);

  ScgSnapshot snapshot() {
    final waveSlice = _cardiacWave.length > _displayWindowSamples
        ? _cardiacWave.sublist(_cardiacWave.length - _displayWindowSamples)
        : List<double>.from(_cardiacWave);

    final respSlice = _respWave.length > _displayWindowSamples
        ? _respWave.sublist(_respWave.length - _displayWindowSamples)
        : List<double>.from(_respWave);

    return ScgSnapshot(
      metrics: _latestMetrics,
      placement: _placement,
      waveform: waveSlice,
      respWaveform: respSlice,
      peakOffsets: _latestPeakOffsets,
      elapsedSeconds: _totalSamples / targetSampleRate,
      sampleCount: _totalSamples,
      latestBeatTimestampMs: _latestBeatTimestampMs,
    );
  }
}
