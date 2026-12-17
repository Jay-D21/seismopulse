import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/dsp/hrv_metrics.dart';
import '../../core/dsp/ppg_processor.dart';
import '../../core/dsp/scg_processor.dart';
import '../../core/dsp/synthetic_signals.dart';
import '../../core/export/session_exporter.dart';
import '../../core/state/app_providers.dart';
import '../../core/storage/biometric_session.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/ibi_tachogram.dart';
import '../../shared/widgets/metric_widgets.dart';
import '../../shared/widgets/oscilloscope_view.dart';
import '../../shared/widgets/poincare_plot.dart';

enum _LabViewMode { wave, poincare, tachogram }

class PulseLabScreen extends ConsumerStatefulWidget {
  const PulseLabScreen({super.key});

  @override
  ConsumerState<PulseLabScreen> createState() => _PulseLabScreenState();
}

class _PulseLabScreenState extends ConsumerState<PulseLabScreen>
    with WidgetsBindingObserver {
  CaptureMode _mode = CaptureMode.scg;
  _LabViewMode _viewMode = _LabViewMode.wave;
  int _targetSeconds = 30; // 0 = Free run
  bool _isRunning = false;
  bool _transitioning = false;
  bool _hapticBeats = false;
  bool _beatFlash = false;
  bool _cameraPermPermanentlyDenied = false;
  String? _statusMessage;

  final ScgProcessor _scgProcessor = ScgProcessor();
  final PpgProcessor _ppgProcessor = PpgProcessor();

  ScgSnapshot _scgSnap = ScgSnapshot.empty;
  PpgSnapshot _ppgSnap = PpgSnapshot.empty;

  StreamSubscription<AccelerometerEvent>? _accelSub;
  CameraController? _cameraController;
  Timer? _uiTimer;
  Timer? _simTimer;
  int _simTick = 0;
  List<SyntheticAccelSample> _simScgSamples = const [];
  List<SyntheticRgbSample> _simPpgSamples = const [];
  int _lastBeatTimestampMs = 0;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _isRunning) {
      _stopCapture(saveIfValid: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cleanupHardware();
    super.dispose();
  }

  Future<void> _toggleCapture() async {
    if (_transitioning) return;
    _transitioning = true;
    try {
      if (_isRunning) {
        await _stopCapture(saveIfValid: true);
      } else {
        await _startCapture();
      }
    } finally {
      _transitioning = false;
    }
  }

  Future<void> _startCapture() async {
    final sim = ref.read(calibrationSimProvider);
    _scgProcessor.reset();
    _ppgProcessor.reset();
    _lastBeatTimestampMs = 0;

    setState(() {
      _isRunning = true;
      _statusMessage = null;
      _cameraPermPermanentlyDenied = false;
      _scgSnap = ScgSnapshot.empty;
      _ppgSnap = PpgSnapshot.empty;
      _startedAt = DateTime.now();
    });

    try {
      await WakelockPlus.enable();
    } catch (_) {}

    if (sim.enabled) {
      _startSimulation(sim);
    } else if (_mode == CaptureMode.scg) {
      _startScgStream();
    } else {
      final ok = await _startPpgCamera();
      if (!ok) {
        if (!mounted) return;
        setState(() => _isRunning = false);
        try {
          await WakelockPlus.disable();
        } catch (_) {}
        return;
      }
    }

    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_isRunning) return;
      final scg = _scgProcessor.snapshot();
      final ppg = _ppgProcessor.snapshot();
      final beatMs =
          _mode == CaptureMode.scg ? scg.latestBeatTimestampMs : ppg.latestBeatTimestampMs;

      if (beatMs > _lastBeatTimestampMs) {
        _lastBeatTimestampMs = beatMs;
        _beatFlash = true;
        if (_hapticBeats) {
          HapticFeedback.selectionClick();
        }
      } else {
        _beatFlash = false;
      }

      setState(() {
        _scgSnap = scg;
        _ppgSnap = ppg;
      });

      final elapsed = _currentElapsedSeconds();
      if (_mode == CaptureMode.scg &&
          !sim.enabled &&
          elapsed >= 3.5 &&
          scg.sampleCount == 0 &&
          _statusMessage == null) {
        setState(() {
          _statusMessage =
              'No accelerometer events received yet. On emulators or desks without IMU sensors, enable DSP Calibration Signal Lab in Guide.';
        });
      }
      if (_targetSeconds > 0 && elapsed >= _targetSeconds) {
        _stopCapture(saveIfValid: true);
      }
    });
  }

  void _startSimulation(CalibrationSimConfig sim) {
    _simTick = 0;
    final totalDur = _targetSeconds > 0 ? _targetSeconds + 2.0 : 120.0;
    if (_mode == CaptureMode.scg) {
      _simScgSamples = SyntheticSignalGenerator.generateScg(
        durationSeconds: totalDur,
        heartRateBpm: sim.heartRateBpm,
        respRateBrpm: sim.respRateBrpm,
      );
      _simTimer?.cancel();
      // Feed 2 samples (20 ms) per 20 ms tick -> real-time 100 Hz replay
      _simTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
        for (var k = 0; k < 2; k++) {
          if (_simTick < _simScgSamples.length) {
            final s = _simScgSamples[_simTick++];
            _scgProcessor.addSample(
              x: s.x,
              y: s.y,
              z: s.z,
              timestampUs: s.timestampUs,
            );
          }
        }
      });
    } else {
      _simPpgSamples = SyntheticSignalGenerator.generatePpg(
        durationSeconds: totalDur,
        heartRateBpm: sim.heartRateBpm,
        respRateBrpm: sim.respRateBrpm,
      );
      _simTimer?.cancel();
      _simTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (_simTick < _simPpgSamples.length) {
          final s = _simPpgSamples[_simTick++];
          _ppgProcessor.addRgbSample(
            red: s.red,
            green: s.green,
            blue: s.blue,
            timestampUs: s.timestampUs,
          );
        }
      });
    }
  }

  void _startScgStream() {
    try {
      _accelSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.fastestInterval,
      ).listen(
        (event) {
          _scgProcessor.addSample(
            x: event.x,
            y: event.y,
            z: event.z,
            timestampUs: event.timestamp.microsecondsSinceEpoch,
          );
        },
        onError: (Object err) {
          if (mounted) {
            setState(() {
              _statusMessage = 'Accelerometer stream error: $err';
            });
          }
        },
      );
    } catch (e) {
      setState(() {
        _statusMessage =
            'Accelerometer unavailable here. Enable Calibration Signal Lab in Guide to test DSP.';
      });
    }
  }

  Future<bool> _startPpgCamera() async {
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        setState(() {
          _cameraPermPermanentlyDenied = status.isPermanentlyDenied;
          _statusMessage = status.isPermanentlyDenied
              ? 'Camera permission permanently denied. Open App Settings to allow Camera PPG or switch to Chest SCG.'
              : 'Camera permission denied. Grant camera access or switch to Chest SCG mode.';
        });
        return false;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _statusMessage =
              'No rear camera detected. Switch to Chest SCG or Calibration Signal Lab.';
        });
        return false;
      }

      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        rear,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup:
            isIos ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );

      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return false;
      }

      try {
        await ctrl.setFlashMode(FlashMode.torch);
      } catch (_) {}

      _cameraController = ctrl;
      await ctrl.startImageStream((CameraImage image) {
        final ts = DateTime.now().microsecondsSinceEpoch;
        RoiRgb roi;
        if (image.format.group == ImageFormatGroup.bgra8888 &&
            image.planes.isNotEmpty) {
          roi = PpgProcessor.extractCenterRoiFromBgra8888(
            width: image.width,
            height: image.height,
            bytes: image.planes[0].bytes,
            bytesPerRow: image.planes[0].bytesPerRow,
          );
        } else if (image.planes.length >= 3) {
          roi = PpgProcessor.extractCenterRoiFromYuv420(
            width: image.width,
            height: image.height,
            yBytes: image.planes[0].bytes,
            uBytes: image.planes[1].bytes,
            vBytes: image.planes[2].bytes,
            yRowStride: image.planes[0].bytesPerRow,
            uvRowStride: image.planes[1].bytesPerRow,
            uvPixelStride: image.planes[1].bytesPerPixel ?? 1,
          );
        } else {
          return;
        }

        _ppgProcessor.addRgbSample(
          red: roi.red,
          green: roi.green,
          blue: roi.blue,
          timestampUs: ts,
        );
      });
      return true;
    } catch (e) {
      setState(() {
        _statusMessage = 'Camera initialization failed: $e';
      });
      return false;
    }
  }

  double _currentElapsedSeconds() {
    if (_startedAt == null) return 0;
    return DateTime.now().difference(_startedAt!).inMilliseconds / 1000.0;
  }

  Future<void> _cleanupHardware() async {
    _uiTimer?.cancel();
    _uiTimer = null;
    _simTimer?.cancel();
    _simTimer = null;
    await _accelSub?.cancel();
    _accelSub = null;

    final cam = _cameraController;
    _cameraController = null;
    if (cam != null) {
      try {
        if (cam.value.isStreamingImages) {
          await cam.stopImageStream();
        }
      } catch (_) {}
      try {
        await cam.setFlashMode(FlashMode.off);
      } catch (_) {}
      try {
        await cam.dispose();
      } catch (_) {}
    }
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  Future<void> _stopCapture({required bool saveIfValid}) async {
    final elapsed = _currentElapsedSeconds().round();
    final snapScg = _scgProcessor.snapshot();
    final snapPpg = _ppgProcessor.snapshot();
    final metrics =
        _mode == CaptureMode.scg ? snapScg.metrics : snapPpg.metrics;
    final waveform =
        _mode == CaptureMode.scg ? snapScg.waveform : snapPpg.waveform;
    final simEnabled = ref.read(calibrationSimProvider).enabled;

    await _cleanupHardware();

    if (!mounted) return;
    setState(() {
      _isRunning = false;
    });

    if (saveIfValid && metrics.bpm >= 35.0 && elapsed >= 8) {
      final session = BiometricSession(
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        mode: _mode,
        durationSec: math.max(1, elapsed),
        bpm: metrics.bpm,
        rmssd: metrics.rmssdMs,
        sdnn: metrics.sdnnMs,
        pnn50: metrics.pnn50Pct,
        lfHf: metrics.lfHfRatio,
        respRate: metrics.respRateBrpm,
        sqi: metrics.sqiPct,
        coherenceScore: metrics.coherenceScore,
        readinessScore: 0,
        isSimulated: simEnabled,
        ibiMs: _mode == CaptureMode.ppg
            ? _ppgProcessor.latestIbis
            : _scgProcessor.latestIbis,
        waveformPreview: waveform.length > 160
            ? waveform.sublist(waveform.length - 160)
            : waveform,
      );
      final saved =
          await ref.read(vaultSessionsProvider.notifier).saveSession(session);
      if (mounted) {
        await _showCompletionSheet(saved);
      }
    } else if (saveIfValid && elapsed >= 3 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Scan too short or signal not yet locked (capture at least 10s with steady contact).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sim = ref.watch(calibrationSimProvider);
    final HrvMetrics metrics =
        _mode == CaptureMode.scg ? _scgSnap.metrics : _ppgSnap.metrics;
    final waveform =
        _mode == CaptureMode.scg ? _scgSnap.waveform : _ppgSnap.waveform;
    final respWave =
        _mode == CaptureMode.scg ? _scgSnap.respWaveform : _ppgSnap.respWaveform;
    final peaks =
        _mode == CaptureMode.scg ? _scgSnap.peakOffsets : _ppgSnap.peakOffsets;

    final elapsed = _isRunning ? _currentElapsedSeconds() : 0.0;
    final progress = _targetSeconds > 0
        ? (elapsed / _targetSeconds).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              'Pulse Lab',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            if (sim.enabled) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.amber.withValues(alpha: 0.5)),
                ),
                child: const Text(
                  'CALIBRATION SIM',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.amber,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: _hapticBeats ? 'Beat Haptics ON' : 'Beat Haptics OFF',
            onPressed: () => setState(() => _hapticBeats = !_hapticBeats),
            icon: Icon(
              _hapticBeats ? Icons.vibration : Icons.sensors_off_outlined,
              color: _hapticBeats ? AppColors.mint : AppColors.textMuted,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // Mode Selector
          SegmentedButton<CaptureMode>(
            segments: const [
              ButtonSegment(
                value: CaptureMode.scg,
                icon: Icon(Icons.monitor_heart_outlined, size: 18),
                label: Text('Chest SCG (100 Hz)'),
              ),
              ButtonSegment(
                value: CaptureMode.ppg,
                icon: Icon(Icons.fingerprint, size: 18),
                label: Text('Camera PPG'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: _isRunning
                ? null
                : (sel) => setState(() {
                      _mode = sel.first;
                      _statusMessage = null;
                    }),
          ),
          const SizedBox(height: 12),

          // Live Placement / Sensor Status Banner
          _StatusGuidanceBanner(
            mode: _mode,
            isRunning: _isRunning,
            scgSnap: _scgSnap,
            ppgSnap: _ppgSnap,
            cameraController: _cameraController,
            simEnabled: sim.enabled,
            errorMessage: _statusMessage,
            showOpenSettings: _cameraPermPermanentlyDenied,
          ),
          const SizedBox(height: 12),

          // Oscilloscope Header + View Switcher + SQI
          Row(
            children: [
              Expanded(
                child: Text(
                  _mode == CaptureMode.scg
                      ? '1–20 Hz SCG · 0.1–0.55 Hz RESP'
                      : '0.65–4.0 Hz PPG · RESP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              SqiBadge(sqi: metrics.sqiPct),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _beatFlash
                      ? AppColors.crimson
                      : (_isRunning ? AppColors.mint.withValues(alpha: 0.4) : AppColors.textMuted),
                  boxShadow: _beatFlash
                      ? [
                          BoxShadow(
                            color: AppColors.crimson.withValues(alpha: 0.7),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isRunning
                      ? (elapsed < 2.5
                          ? 'Stabilizing IIR filters (${(2.5 - elapsed).toStringAsFixed(1)}s)...'
                          : 'Live Pulse · ${metrics.validBeatCount} beats')
                      : 'Standby',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              _CompactViewToggle(
                selected: _viewMode,
                onChanged: (v) => setState(() => _viewMode = v),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_viewMode == _LabViewMode.wave)
            OscilloscopeView(
              waveform: waveform,
              respWaveform: respWave,
              peakOffsets: peaks,
              traceColor: _mode == CaptureMode.scg ? AppColors.mint : AppColors.cyan,
              emptyHint: _isRunning
                  ? 'Filtering initial transients (~2.5s)...'
                  : _mode == CaptureMode.scg
                      ? 'Tap Start, lie flat, and rest phone on your sternum'
                      : 'Tap Start and gently cover rear lens + flash with fingertip',
            )
          else if (_viewMode == _LabViewMode.poincare)
            PoincarePlot(
              ibiMs: _mode == CaptureMode.scg
                  ? _scgProcessor.latestIbis
                  : _ppgProcessor.latestIbis,
              height: 150,
            )
          else
            IbiTachogramView(
              ibiMs: _mode == CaptureMode.scg
                  ? _scgProcessor.latestIbis
                  : _ppgProcessor.latestIbis,
              height: 190,
              accent: _mode == CaptureMode.scg ? AppColors.mint : AppColors.cyan,
            ),

          if (_isRunning && _targetSeconds > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: AppColors.surface,
                valueColor: AlwaysStoppedAnimation<Color>(
                  _mode == CaptureMode.scg ? AppColors.mint : AppColors.cyan,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Elapsed ${elapsed.toStringAsFixed(0)}s / ${_targetSeconds}s',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
                Text(
                  '${metrics.validBeatCount} beats detected',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // Duration Presets + Capture Action
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [30, 45, 60, 0].map((sec) {
                    final selected = _targetSeconds == sec;
                    return ChoiceChip(
                      label: Text(sec == 0 ? 'Free' : '${sec}s'),
                      selected: selected,
                      onSelected: _isRunning
                          ? null
                          : (_) => setState(() => _targetSeconds = sec),
                      selectedColor: AppColors.mint.withValues(alpha: 0.2),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.mint : AppColors.textSecondary,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _isRunning ? AppColors.crimson : AppColors.mint,
                  foregroundColor:
                      _isRunning ? Colors.white : AppColors.obsidian,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _toggleCapture,
                icon: Icon(_isRunning ? Icons.stop_rounded : Icons.play_arrow_rounded),
                label: Text(
                  _isRunning ? 'Stop & Save' : 'Start Scan',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Live Biometric Telemetry Grid
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.68,
            children: [
              TelemetryMetricTile(
                label: 'HEART RATE',
                value: metrics.bpm > 0 ? metrics.bpm.toStringAsFixed(0) : '--',
                unit: 'BPM',
                accent: AppColors.mint,
                subtitle: metrics.meanIbiMs > 0
                    ? 'Mean IBI ${metrics.meanIbiMs.toStringAsFixed(0)} ms'
                    : 'Awaiting beats',
              ),
              TelemetryMetricTile(
                label: 'RMSSD (VAGAL HRV)',
                value: metrics.rmssdMs > 0
                    ? metrics.rmssdMs.toStringAsFixed(1)
                    : '--',
                unit: 'ms',
                accent: AppColors.cyan,
                subtitle: metrics.autonomicStateLabel,
              ),
              TelemetryMetricTile(
                label: 'SDNN',
                value: metrics.sdnnMs > 0
                    ? metrics.sdnnMs.toStringAsFixed(1)
                    : '--',
                unit: 'ms',
                accent: AppColors.violet,
                subtitle: 'pNN50 ${metrics.pnn50Pct.toStringAsFixed(0)}%',
              ),
              TelemetryMetricTile(
                label: 'RESPIRATION',
                value: metrics.respRateBrpm > 0
                    ? metrics.respRateBrpm.toStringAsFixed(1)
                    : '--',
                unit: 'BrPM',
                accent: AppColors.amber,
                subtitle: 'Coherence ${(metrics.coherenceScore * 100).toStringAsFixed(0)}%',
              ),
            ],
          ),
          const SizedBox(height: 12),
          AutonomicSpectrumBar(
            lfPower: metrics.lfPower,
            hfPower: metrics.hfPower,
            lfHfRatio: metrics.lfHfRatio,
          ),
        ],
      ),
    );
  }

  Future<void> _showCompletionSheet(BiometricSession session) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${session.mode.label} Scan Saved',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${session.durationSec}s · Readiness ${session.readinessScore.toStringAsFixed(0)}/100',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                SqiBadge(sqi: session.sqi),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TelemetryMetricTile(
                    label: 'BPM',
                    value: session.bpm.toStringAsFixed(0),
                    unit: 'bpm',
                    accent: AppColors.mint,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TelemetryMetricTile(
                    label: 'RMSSD',
                    value: session.rmssd.toStringAsFixed(1),
                    unit: 'ms',
                    accent: AppColors.cyan,
                  ),
                ),
              ],
            ),
            if (session.ibiMs.length >= 3) ...[
              const SizedBox(height: 12),
              PoincarePlot(ibiMs: session.ibiMs, height: 145),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await SessionExporter.shareMarkdown(session);
                      } catch (_) {}
                    },
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text('Export Report'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.mint,
                      foregroundColor: AppColors.obsidian,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusGuidanceBanner extends StatelessWidget {
  const _StatusGuidanceBanner({
    required this.mode,
    required this.isRunning,
    required this.scgSnap,
    required this.ppgSnap,
    required this.cameraController,
    required this.simEnabled,
    required this.errorMessage,
    required this.showOpenSettings,
  });

  final CaptureMode mode;
  final bool isRunning;
  final ScgSnapshot scgSnap;
  final PpgSnapshot ppgSnap;
  final CameraController? cameraController;
  final bool simEnabled;
  final String? errorMessage;
  final bool showOpenSettings;

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.crimson.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.crimson.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.crimson, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                errorMessage!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
              ),
            ),
            if (showOpenSettings) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: openAppSettings,
                child: const Text('Settings'),
              ),
            ],
          ],
        ),
      );
    }

    String title;
    String subtitle;
    Color accent;
    IconData icon;

    if (!isRunning) {
      if (mode == CaptureMode.scg) {
        title = simEnabled
            ? 'Ready · Synthetic Chest SCG Generator Armed'
            : 'Chest SCG · Supine Placement';
        subtitle = simEnabled
            ? 'Tap Start Scan to inject synthetic 100 Hz cardiac + respiratory waveforms.'
            : 'Lie flat on your back and place phone screen-up on lower sternum.';
        accent = AppColors.mint;
        icon = Icons.airline_seat_flat_outlined;
      } else {
        title = simEnabled
            ? 'Ready · Synthetic Optical PPG Armed'
            : 'Optical PPG · Rear Camera + Flash';
        subtitle = simEnabled
            ? 'Tap Start Scan to inject synthetic 30 Hz arterial blood volume pulses.'
            : 'Cover rear camera lens & flash gently with index fingertip.';
        accent = AppColors.cyan;
        icon = Icons.touch_app_outlined;
      }
    } else if (mode == CaptureMode.scg) {
      switch (scgSnap.placement) {
        case PlacementQuality.good:
          title = 'Chest Contact Locked · 100 Hz IMU Active';
          subtitle = 'Hold still & breathe naturally for clean AO valve detection.';
          accent = AppColors.mint;
          icon = Icons.check_circle_outline;
          break;
        case PlacementQuality.tilted:
          title = 'Phone Tilted — Lay Flat on Chest';
          subtitle = 'Keep screen facing up so gravity aligns cleanly along Z-axis.';
          accent = AppColors.amber;
          icon = Icons.screen_rotation_alt;
          break;
        case PlacementQuality.motionArtifact:
          title = 'Motion Artifact Detected';
          subtitle = 'Pause speaking or shifting so micro-vibrations settle.';
          accent = AppColors.crimson;
          icon = Icons.waves;
          break;
        case PlacementQuality.waiting:
          title = 'Acquiring 100 Hz Accelerometer...';
          subtitle = 'Stabilizing Butterworth IIR bandpass filters.';
          accent = AppColors.cyan;
          icon = Icons.hourglass_top;
          break;
      }
    } else {
      if (ppgSnap.fingerDetected || simEnabled) {
        title = 'Finger Optical Coupling Locked';
        subtitle = 'Keep gentle, even pressure over lens + flash.';
        accent = AppColors.mint;
        icon = Icons.favorite_border;
      } else {
        title = 'Place Fingertip Over Rear Camera & Flash';
        subtitle =
            'Waiting for red hemoglobin glow (Red intensity: ${ppgSnap.redIntensity.toStringAsFixed(0)}).';
        accent = AppColors.amber;
        icon = Icons.fingerprint;
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          if (mode == CaptureMode.ppg &&
              cameraController != null &&
              cameraController!.value.isInitialized)
            ClipOval(
              child: SizedBox(
                width: 44,
                height: 44,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: cameraController!.value.previewSize?.height ?? 44,
                    height: cameraController!.value.previewSize?.width ?? 44,
                    child: CameraPreview(cameraController!),
                  ),
                ),
              ),
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 22),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactViewToggle extends StatelessWidget {
  const _CompactViewToggle({
    required this.selected,
    required this.onChanged,
  });

  final _LabViewMode selected;
  final ValueChanged<_LabViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _pill('Wave', _LabViewMode.wave),
          _pill('Poincaré', _LabViewMode.poincare),
          _pill('IBI', _LabViewMode.tachogram),
        ],
      ),
    );
  }

  Widget _pill(String label, _LabViewMode mode) {
    final active = selected == mode;
    return InkWell(
      onTap: () => onChanged(mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? AppColors.mint.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: active ? AppColors.mint : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}
