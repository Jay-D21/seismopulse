import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:seismopulse/core/dsp/biquad_filter.dart';
import 'package:seismopulse/core/dsp/fft_analyzer.dart';
import 'package:seismopulse/core/dsp/hrv_metrics.dart';
import 'package:seismopulse/core/dsp/peak_detector.dart';
import 'package:seismopulse/core/dsp/ppg_processor.dart';
import 'package:seismopulse/core/dsp/scg_processor.dart';
import 'package:seismopulse/core/dsp/synthetic_signals.dart';

void main() {
  group('ButterworthBandpass & BiquadFilter', () {
    test('attenuates DC drift and high-frequency noise while passing 2 Hz', () {
      final bp = ButterworthBandpass(
        sampleRate: 100.0,
        lowCutHz: 0.8,
        highCutHz: 15.0,
      );

      // Feed 5 seconds of 0.05 Hz drift + 3 Hz signal + 42 Hz noise
      final out = <double>[];
      for (var i = 0; i < 500; i++) {
        final t = i / 100.0;
        final drift = 10.0 * math.sin(2 * math.pi * 0.05 * t);
        final pass = 1.0 * math.sin(2 * math.pi * 3.0 * t);
        final hiNoise = 2.0 * math.sin(2 * math.pi * 42.0 * t);
        out.add(bp.process(drift + pass + hiNoise));
      }

      // Measure steady-state RMS over last 2 seconds
      final steady = out.sublist(300);
      final rms = math.sqrt(
        steady.map((v) => v * v).reduce((a, b) => a + b) / steady.length,
      );
      // 1.0 amplitude sine has RMS ~0.707; drift (10.0) & 42 Hz (2.0) must be crushed
      expect(rms, greaterThan(0.55));
      expect(rms, lessThan(0.85));
    });

    test('handles NaN and infinity safely without poisoning filter state', () {
      final bp = ButterworthBandpass(
        sampleRate: 100.0,
        lowCutHz: 1.0,
        highCutHz: 20.0,
      );
      expect(bp.process(double.nan), 0.0);
      expect(bp.process(double.infinity), 0.0);
      expect(bp.process(1.0).isFinite, isTrue);
    });
  });

  group('FftAnalyzer & PeakDetector', () {
    test('recovers dominant frequency accurately with parabolic bin refinement', () {
      const fs = 100.0;
      const targetHz = 1.28; // 76.8 BPM (non-bin-aligned)
      final samples = List<double>.generate(
        1000,
        (i) => math.sin(2 * math.pi * targetHz * (i / fs)),
      );
      final res = FftAnalyzer.dominantFrequency(
        samples: samples,
        sampleRate: fs,
        minHz: 0.6,
        maxHz: 3.0,
      );
      expect((res.frequencyHz - targetHz).abs(), lessThan(0.03));
      expect(res.snr, greaterThan(5.0));
    });

    test('PeakDetector rejects physiological outliers and ectopic spikes', () {
      // Simulate clean 800 ms beats with one 200 ms double-trigger and one 2400 ms miss
      final rawIbis = [800.0, 810.0, 790.0, 210.0, 805.0, 2200.0, 795.0, 802.0];
      final fakePeaks = <DetectedPeak>[
        const DetectedPeak(sampleIndex: 0, refinedIndex: 0, amplitude: 1),
      ];
      var accSamples = 0.0;
      for (final ibi in rawIbis) {
        accSamples += (ibi / 1000.0) * 100.0;
        fakePeaks.add(
          DetectedPeak(
            sampleIndex: accSamples.round(),
            refinedIndex: accSamples,
            amplitude: 1,
          ),
        );
      }

      final valid = PeakDetector.extractValidIbis(
        peaks: fakePeaks,
        sampleRate: 100.0,
      );
      expect(valid.every((v) => v >= 750 && v <= 850), isTrue);
      expect(valid.length, 6);
    });

    test('HrvCalculator computes accurate RMSSD, SDNN, pNN50, and Poincare SD1/SD2', () {
      // Alternating 800 ms / 860 ms -> delta = 60 ms -> RMSSD = 60, pNN50 = 100%
      final ibis = [800.0, 860.0, 800.0, 860.0, 800.0, 860.0];
      final metrics = HrvCalculator.compute(ibisMs: ibis, sqiPct: 90);
      expect(metrics.rmssdMs, closeTo(60.0, 0.5));
      expect(metrics.pnn50Pct, closeTo(100.0, 0.1));
      expect(metrics.sdnnMs, closeTo(32.86, 0.5));
      expect(metrics.bpm, closeTo(72.3, 0.5));

      final poincare = HrvCalculator.computePoincare(ibis);
      expect(poincare.sd1Ms, closeTo(60.0 / math.sqrt2, 0.2));
      expect(poincare.sd2Ms, greaterThan(0.0));
      expect(HrvCalculator.computePoincare(const [800.0]).sd1Ms, 0.0);
    });
  });

  group('ScgProcessor (100 Hz Chest Seismocardiography)', () {
    test('recovers 64 BPM and 14 BrPM from synthetic chest SCG stream', () {
      final processor = ScgProcessor();
      final samples = SyntheticSignalGenerator.generateScg(
        durationSeconds: 26.0,
        heartRateBpm: 64.0,
        respRateBrpm: 14.0,
        rsaAmplitudeBpm: 3.0,
      );

      for (final s in samples) {
        processor.addSample(
          x: s.x,
          y: s.y,
          z: s.z,
          timestampUs: s.timestampUs,
        );
      }

      final snap = processor.snapshot();
      expect(snap.placement, PlacementQuality.good);
      expect(snap.metrics.bpm, closeTo(64.0, 3.5));
      expect(snap.metrics.respRateBrpm, closeTo(14.0, 2.5));
      expect(snap.metrics.sqiPct, greaterThan(45.0));
      expect(snap.waveform.length, 350);
      expect(processor.latestIbis.length, greaterThanOrEqualTo(10));

      processor.reset();
      expect(processor.latestIbis, isEmpty);
      expect(processor.snapshot().sampleCount, 0);
    });

    test('recovers low (50 BPM) and elevated (118 BPM) SCG rates cleanly', () {
      for (final targetBpm in [50.0, 118.0]) {
        final processor = ScgProcessor();
        final samples = SyntheticSignalGenerator.generateScg(
          durationSeconds: 22.0,
          heartRateBpm: targetBpm,
          respRateBrpm: 12.0,
          rsaAmplitudeBpm: 2.0,
          seed: 17,
        );
        for (final s in samples) {
          processor.addSample(
            x: s.x,
            y: s.y,
            z: s.z,
            timestampUs: s.timestampUs,
          );
        }
        expect(processor.snapshot().metrics.bpm, closeTo(targetBpm, 4.5));
      }
    });

    test('recovers 86 BPM with jittered timestamps and OS pause resilience', () {
      final processor = ScgProcessor();
      final samples = SyntheticSignalGenerator.generateScg(
        durationSeconds: 20.0,
        heartRateBpm: 86.0,
        respRateBrpm: 16.0,
        rsaAmplitudeBpm: 2.0,
        seed: 7,
      );

      final rng = math.Random(11);
      for (var i = 0; i < samples.length; i++) {
        final s = samples[i];
        // Inject jitter up to +/- 3ms and a 500ms OS background gap mid-way
        final jitterUs = (rng.nextInt(6000) - 3000);
        final gapOffset = i >= 900 ? 500000 : 0;
        processor.addSample(
          x: s.x,
          y: s.y,
          z: s.z,
          timestampUs: math.max(0, s.timestampUs + jitterUs + gapOffset),
        );
      }

      final snap = processor.snapshot();
      expect(snap.metrics.bpm, closeTo(86.0, 4.0));
    });

    test('flags tilted placement and motion spikes accurately', () {
      final processor = ScgProcessor();
      // Phone held vertically (X ~ 9.8, Z ~ 0.2)
      for (var i = 0; i < 60; i++) {
        processor.addSample(
          x: 9.75,
          y: 0.1,
          z: 0.2,
          timestampUs: i * 10000,
        );
      }
      expect(processor.snapshot().placement, PlacementQuality.tilted);

      // Motion spike (14.5 m/s^2 total magnitude while flat)
      for (var i = 60; i < 120; i++) {
        processor.addSample(
          x: 0.2,
          y: 0.2,
          z: 14.5,
          timestampUs: i * 10000,
        );
      }
      expect(processor.snapshot().placement, PlacementQuality.motionArtifact);
    });
  });

  group('PpgProcessor (30 Hz Optical Camera PPG)', () {
    test('recovers 72 BPM and HRV metrics from synthetic RGB finger stream', () {
      final processor = PpgProcessor();
      final samples = SyntheticSignalGenerator.generatePpg(
        durationSeconds: 24.0,
        heartRateBpm: 72.0,
        respRateBrpm: 12.0,
        rsaAmplitudeBpm: 4.0,
      );

      for (final s in samples) {
        processor.addRgbSample(
          red: s.red,
          green: s.green,
          blue: s.blue,
          timestampUs: s.timestampUs,
        );
      }

      final snap = processor.snapshot();
      expect(snap.fingerDetected, isTrue);
      expect(snap.metrics.bpm, closeTo(72.0, 3.0));
      expect(snap.metrics.rmssdMs, greaterThan(5.0));
      expect(snap.metrics.sqiPct, greaterThan(50.0));
      expect(snap.respWaveform, isNotEmpty);
    });

    test('rejects uncovered camera frames (no finger present)', () {
      final processor = PpgProcessor();
      for (var i = 0; i < 120; i++) {
        processor.addRgbSample(
          red: 90,
          green: 92,
          blue: 95,
          timestampUs: i * 33333,
        );
      }
      final snap = processor.snapshot();
      expect(snap.fingerDetected, isFalse);
      expect(snap.metrics.bpm, 0.0);
    });

    test('YUV420 and BGRA8888 ROI extractors compute accurate channel averages', () {
      const w = 40;
      const h = 40;
      final bgra = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        bgra[i * 4 + 0] = 20; // B
        bgra[i * 4 + 1] = 110; // G
        bgra[i * 4 + 2] = 220; // R
        bgra[i * 4 + 3] = 255; // A
      }
      final roi = PpgProcessor.extractCenterRoiFromBgra8888(
        width: w,
        height: h,
        bytes: bgra,
        bytesPerRow: w * 4,
      );
      expect(roi.red, closeTo(220, 0.1));
      expect(roi.green, closeTo(110, 0.1));
      expect(roi.blue, closeTo(20, 0.1));

      // YUV420 neutral bright red check (Y=120, U=90, V=210)
      final yBytes = Uint8List.fromList(List<int>.filled(w * h, 120));
      final uBytes = Uint8List.fromList(List<int>.filled((w ~/ 2) * (h ~/ 2), 90));
      final vBytes = Uint8List.fromList(List<int>.filled((w ~/ 2) * (h ~/ 2), 210));
      final yuvRoi = PpgProcessor.extractCenterRoiFromYuv420(
        width: w,
        height: h,
        yBytes: yBytes,
        uBytes: uBytes,
        vBytes: vBytes,
        yRowStride: w,
        uvRowStride: w ~/ 2,
        uvPixelStride: 1,
      );
      expect(yuvRoi.red, greaterThan(200));
      expect(yuvRoi.red, greaterThan(yuvRoi.blue));
    });

    test('flatline gravity input and non-monotonic timestamps do not hallucinate beats', () {
      final scg = ScgProcessor();
      for (var i = 0; i < 600; i++) {
        // Constant flat gravity + duplicate/backward timestamps interspersed
        final ts = i == 50 ? 40 * 10000 : i * 10000;
        scg.addSample(x: 0.0, y: 0.0, z: 9.80665, timestampUs: ts);
      }
      final scgSnap = scg.snapshot();
      expect(scgSnap.placement, PlacementQuality.good);
      expect(scgSnap.metrics.bpm, 0.0);
      expect(scg.latestIbis, isEmpty);

      final ppg = PpgProcessor();
      for (var i = 0; i < 180; i++) {
        final ts = i == 25 ? 20 * 33333 : i * 33333;
        ppg.addRgbSample(
          red: 210.0,
          green: 112.0,
          blue: 26.0,
          timestampUs: ts,
        );
      }
      expect(ppg.snapshot().fingerDetected, isTrue);
      expect(ppg.snapshot().metrics.bpm, 0.0);

      ppg.reset();
      expect(ppg.snapshot().fingerDetected, isFalse);
      expect(ppg.latestIbis, isEmpty);
    });

    test('PpgProcessor recovers cleanly after finger removal and re-placement', () {
      final ppg = PpgProcessor();
      final phase1 = SyntheticSignalGenerator.generatePpg(
        durationSeconds: 12.0,
        heartRateBpm: 70.0,
        seed: 3,
      );
      for (final s in phase1) {
        ppg.addRgbSample(
          red: s.red,
          green: s.green,
          blue: s.blue,
          timestampUs: s.timestampUs,
        );
      }
      expect(ppg.snapshot().fingerDetected, isTrue);

      // Remove finger for 1 second
      final lastTs = phase1.last.timestampUs;
      for (var i = 1; i <= 30; i++) {
        ppg.addRgbSample(
          red: 60.0,
          green: 60.0,
          blue: 65.0,
          timestampUs: lastTs + i * 33333,
        );
      }
      expect(ppg.snapshot().fingerDetected, isFalse);

      // Re-place finger and confirm re-lock without NaN/crash
      final phase2 = SyntheticSignalGenerator.generatePpg(
        durationSeconds: 16.0,
        heartRateBpm: 82.0,
        seed: 5,
      );
      for (final s in phase2) {
        ppg.addRgbSample(
          red: s.red,
          green: s.green,
          blue: s.blue,
          timestampUs: lastTs + 2000000 + s.timestampUs,
        );
      }
      final snap = ppg.snapshot();
      expect(snap.fingerDetected, isTrue);
      expect(snap.metrics.bpm.isFinite, isTrue);
      expect(snap.metrics.bpm, closeTo(82.0, 4.5));
    });

    test('ScgProcessor ignores NaN, Infinity, and backward timestamps safely', () {
      final scg = ScgProcessor();
      scg.addSample(x: double.nan, y: 0, z: 9.8, timestampUs: 0);
      scg.addSample(x: 0, y: double.infinity, z: 9.8, timestampUs: 10000);
      expect(scg.snapshot().sampleCount, 0);

      scg.addSample(x: 0.0, y: 0.0, z: 9.8, timestampUs: 100000);
      scg.addSample(x: 0.0, y: 0.0, z: 9.8, timestampUs: 50000); // backward
      expect(scg.snapshot().sampleCount, 1);
    });
  });
}
