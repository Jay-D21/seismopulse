import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/dsp/scg_processor.dart';
import '../../core/dsp/synthetic_signals.dart';
import '../../core/export/session_exporter.dart';
import '../../core/state/app_providers.dart';
import '../../core/storage/biometric_session.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/bio_plasma_orb.dart';
import '../../shared/widgets/metric_widgets.dart';
import '../../shared/widgets/poincare_plot.dart';

class BreathProtocol {
  const BreathProtocol({
    required this.name,
    required this.inhaleSec,
    required this.holdInSec,
    required this.exhaleSec,
    required this.holdOutSec,
  });

  final String name;
  final double inhaleSec;
  final double holdInSec;
  final double exhaleSec;
  final double holdOutSec;

  double get cycleSec => inhaleSec + holdInSec + exhaleSec + holdOutSec;
  double get brpm => 60.0 / cycleSec;

  String get cadenceLabel {
    final parts = <String>['${_fmt(inhaleSec)}s In'];
    if (holdInSec > 0) parts.add('${_fmt(holdInSec)}s Hold');
    parts.add('${_fmt(exhaleSec)}s Out');
    if (holdOutSec > 0) parts.add('${_fmt(holdOutSec)}s Rest');
    return parts.join(' · ');
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

class CoherenceScreen extends ConsumerStatefulWidget {
  const CoherenceScreen({super.key});

  @override
  ConsumerState<CoherenceScreen> createState() => _CoherenceScreenState();
}

class _CoherenceScreenState extends ConsumerState<CoherenceScreen>
    with WidgetsBindingObserver {
  static const _protocols = [
    BreathProtocol(
      name: '0.1 Hz Resonance',
      inhaleSec: 5.5,
      holdInSec: 0,
      exhaleSec: 5.5,
      holdOutSec: 0,
    ),
    BreathProtocol(
      name: 'Coherence 6.0',
      inhaleSec: 5.0,
      holdInSec: 0,
      exhaleSec: 5.0,
      holdOutSec: 0,
    ),
    BreathProtocol(
      name: 'Box Calm',
      inhaleSec: 4.0,
      holdInSec: 4.0,
      exhaleSec: 4.0,
      holdOutSec: 4.0,
    ),
    BreathProtocol(
      name: '4-7-8 Parasympathetic',
      inhaleSec: 4.0,
      holdInSec: 7.0,
      exhaleSec: 8.0,
      holdOutSec: 0,
    ),
  ];

  int _protocolIdx = 0;
  int _targetMinutes = 3; // 0 = Free run
  bool _running = false;
  bool _stopping = false;
  bool _liveScgCoupling = false;
  bool _hapticCues = true;
  bool _noSensorHint = false;

  Timer? _tickTimer;
  Timer? _simTimer;
  List<SyntheticAccelSample> _simSamples = const [];
  int _simTick = 0;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  final ScgProcessor _scg = ScgProcessor();

  double _elapsedSec = 0.0;
  double _breathPhase = 0.2;
  double _phaseRemainingSec = 0.0;
  String _phaseLabel = 'Ready';
  String _lastPhaseLabel = '';
  double _pulseRipple = 0.0;
  int _lastBeatMs = 0;
  double _coherence = 0.35;
  double _liveBpm = 0.0;
  double _liveRmssd = 0.0;
  PlacementQuality _livePlacement = PlacementQuality.waiting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _running) {
      _stopSession(save: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cleanupTimersAndSensors();
    super.dispose();
  }

  Future<void> _toggleSession() async {
    if (_stopping) return;
    if (_running) {
      await _stopSession(save: true);
    } else {
      await _startSession();
    }
  }

  Future<void> _startSession() async {
    final proto = _protocols[_protocolIdx];
    final sim = ref.read(calibrationSimProvider);
    _scg.reset();
    _elapsedSec = 0.0;
    _lastPhaseLabel = '';
    _lastBeatMs = 0;
    _simTick = 0;
    _livePlacement = PlacementQuality.waiting;
    _liveBpm = 0.0;
    _liveRmssd = 0.0;
    _coherence = 0.35;
    _noSensorHint = false;

    setState(() => _running = true);

    try {
      await WakelockPlus.enable();
    } catch (_) {}
    if (!mounted || !_running) return;

    if (_liveScgCoupling) {
      if (sim.enabled) {
        _simSamples = SyntheticSignalGenerator.generateScg(
          durationSeconds: 180.0,
          heartRateBpm: sim.heartRateBpm,
          respRateBrpm: proto.brpm,
          rsaAmplitudeBpm: 6.5,
          seed: 77,
        );
        _simTimer?.cancel();
        _simTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
          for (var k = 0; k < 2; k++) {
            if (_simTick < _simSamples.length) {
              final s = _simSamples[_simTick++];
              _scg.addSample(
                x: s.x,
                y: s.y,
                z: s.z,
                timestampUs: s.timestampUs,
              );
            }
          }
        });
      } else {
        try {
          _accelSub = accelerometerEventStream(
            samplingPeriod: SensorInterval.fastestInterval,
          ).listen((e) {
            _scg.addSample(
              x: e.x,
              y: e.y,
              z: e.z,
              timestampUs: e.timestamp.microsecondsSinceEpoch,
            );
          });
        } catch (_) {}
      }
    }

    const dt = 0.033; // ~30 Hz smooth UI phase driver
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted || !_running) return;
      _elapsedSec += dt;
      final activeProto = _protocols[_protocolIdx];
      final pos = _elapsedSec % activeProto.cycleSec;

      double phase;
      double remaining;
      String label;
      if (pos < activeProto.inhaleSec) {
        final t = pos / activeProto.inhaleSec;
        phase = 0.5 - 0.5 * math.cos(t * math.pi);
        remaining = activeProto.inhaleSec - pos;
        label = 'Inhale';
      } else if (pos < activeProto.inhaleSec + activeProto.holdInSec) {
        phase = 1.0;
        remaining = activeProto.inhaleSec + activeProto.holdInSec - pos;
        label = 'Hold';
      } else if (pos <
          activeProto.inhaleSec + activeProto.holdInSec + activeProto.exhaleSec) {
        final t = (pos - activeProto.inhaleSec - activeProto.holdInSec) /
            activeProto.exhaleSec;
        phase = 0.5 + 0.5 * math.cos(t * math.pi);
        remaining = activeProto.inhaleSec +
            activeProto.holdInSec +
            activeProto.exhaleSec -
            pos;
        label = 'Exhale';
      } else {
        phase = 0.0;
        remaining = activeProto.cycleSec - pos;
        label = 'Rest';
      }

      if (_hapticCues && label != _lastPhaseLabel) {
        _lastPhaseLabel = label;
        HapticFeedback.lightImpact();
      }

      var ripple = (_pulseRipple - 0.05).clamp(0.0, 1.0);
      var coh = _coherence;
      var bpm = _liveBpm;
      var rmssd = _liveRmssd;
      var placement = _livePlacement;

      if (_liveScgCoupling) {
        final snap = _scg.snapshot();
        placement = snap.placement;
        if (!sim.enabled && _elapsedSec >= 3.5 && snap.sampleCount == 0) {
          _noSensorHint = true;
        }
        if (snap.latestBeatTimestampMs > _lastBeatMs) {
          _lastBeatMs = snap.latestBeatTimestampMs;
          ripple = 1.0;
        }
        if (snap.metrics.coherenceScore > 0) {
          coh = snap.metrics.coherenceScore;
        } else if (snap.metrics.validBeatCount >= 4 &&
            snap.placement == PlacementQuality.good) {
          // Smooth transitional coherence estimate while gathering the 12-beat FFT window
          coh = (0.35 + (snap.metrics.sqiPct / 100.0) * 0.40).clamp(0.35, 0.75);
        }
        bpm = snap.metrics.bpm;
        rmssd = snap.metrics.rmssdMs;
      } else {
        // Gentle respiratory-synced coherence ramp when pacing without chest sensor
        coh = (0.35 + (_elapsedSec / 90.0) * 0.60).clamp(0.35, 0.95);
      }

      setState(() {
        _breathPhase = phase;
        _phaseRemainingSec = math.max(0.0, remaining);
        _phaseLabel = label;
        _pulseRipple = ripple;
        _coherence = coh;
        _liveBpm = bpm;
        _liveRmssd = rmssd;
        _livePlacement = placement;
      });

      if (_targetMinutes > 0 && _elapsedSec >= _targetMinutes * 60.0) {
        if (_hapticCues) {
          HapticFeedback.mediumImpact();
        }
        _stopSession(save: true);
      }
    });
  }

  Future<void> _cleanupTimersAndSensors() async {
    _tickTimer?.cancel();
    _tickTimer = null;
    _simTimer?.cancel();
    _simTimer = null;
    await _accelSub?.cancel();
    _accelSub = null;
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  Future<void> _stopSession({required bool save}) async {
    if (_stopping) return;
    _stopping = true;
    try {
      _tickTimer?.cancel();
      _tickTimer = null;
      _simTimer?.cancel();
      _simTimer = null;

      final duration = _elapsedSec.round();
      final snap = _scg.snapshot();
      final simEnabled = ref.read(calibrationSimProvider).enabled;
      final proto = _protocols[_protocolIdx];
      final cyclesCompleted = (_elapsedSec / proto.cycleSec).floor();
      if (mounted) {
        setState(() {
          _running = false;
          _phaseLabel = 'Ready';
          _phaseRemainingSec = 0.0;
        });
      }

      await _cleanupTimersAndSensors();
      if (!mounted) return;

      if (save && duration >= 15) {
        final hasLiveCardio = _liveScgCoupling && snap.metrics.bpm >= 35.0;
        final session = BiometricSession(
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
          mode: CaptureMode.coherence,
          durationSec: duration,
          bpm: hasLiveCardio ? snap.metrics.bpm : 0.0,
          rmssd: hasLiveCardio ? snap.metrics.rmssdMs : 0.0,
          sdnn: hasLiveCardio ? snap.metrics.sdnnMs : 0.0,
          pnn50: hasLiveCardio ? snap.metrics.pnn50Pct : 0.0,
          lfHf: hasLiveCardio ? snap.metrics.lfHfRatio : 1.0,
          respRate: proto.brpm,
          sqi: hasLiveCardio ? snap.metrics.sqiPct : 100.0,
          coherenceScore: _coherence,
          readinessScore: 0,
          isSimulated: _liveScgCoupling && simEnabled,
          ibiMs: hasLiveCardio ? _scg.latestIbis : const [],
          notes:
              '${proto.name} (${proto.brpm.toStringAsFixed(1)} BrPM · $cyclesCompleted cycles)',
        );
        final saved =
            await ref.read(vaultSessionsProvider.notifier).saveSession(session);
        if (mounted) {
          await _showCoherenceSummarySheet(
            saved,
            cyclesCompleted: cyclesCompleted,
          );
        }
      } else if (save && duration >= 3 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Breathe for at least 15 seconds to save a Coherence session to your Vault.',
            ),
          ),
        );
      }
    } finally {
      _stopping = false;
    }
  }

  Future<void> _showCoherenceSummarySheet(
    BiometricSession session, {
    required int cyclesCompleted,
  }) async {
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
                    const Text(
                      'Coherence Session Saved',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${session.durationSec}s · $cyclesCompleted breath cycles · ${session.respRate.toStringAsFixed(1)} BrPM',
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
                    label: 'COHERENCE',
                    value: (session.coherenceScore * 100).toStringAsFixed(0),
                    unit: '%',
                    accent: AppColors.mint,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TelemetryMetricTile(
                    label: session.bpm > 0 ? 'LOCKED HRV' : 'CADENCE',
                    value: session.bpm > 0
                        ? session.rmssd.toStringAsFixed(1)
                        : session.respRate.toStringAsFixed(1),
                    unit: session.bpm > 0 ? 'ms' : 'BrPM',
                    accent: AppColors.cyan,
                    subtitle: session.bpm > 0
                        ? '${session.bpm.toStringAsFixed(0)} BPM'
                        : 'Resonance Pacer',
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

  @override
  Widget build(BuildContext context) {
    final proto = _protocols[_protocolIdx];
    final sim = ref.watch(calibrationSimProvider);
    final mins = (_elapsedSec ~/ 60).toString().padLeft(2, '0');
    final secs = (_elapsedSec.toInt() % 60).toString().padLeft(2, '0');
    final activeCycle = (_elapsedSec / proto.cycleSec).floor() + 1;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              'Coherence Orb',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            if (sim.enabled && _liveScgCoupling) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.amber.withValues(alpha: 0.5),
                  ),
                ),
                child: const Text(
                  'SIM LOCK',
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
            tooltip: _hapticCues ? 'Phase Haptics ON' : 'Phase Haptics OFF',
            onPressed: () => setState(() => _hapticCues = !_hapticCues),
            icon: Icon(
              _hapticCues ? Icons.vibration : Icons.notifications_off_outlined,
              color: _hapticCues ? AppColors.mint : AppColors.textMuted,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // Protocol Chips
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _protocols.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final p = _protocols[idx];
                final selected = idx == _protocolIdx;
                return ChoiceChip(
                  label: Text('${p.name} · ${p.brpm.toStringAsFixed(1)} BrPM'),
                  selected: selected,
                  onSelected: _running
                      ? null
                      : (_) => setState(() => _protocolIdx = idx),
                  selectedColor: AppColors.mint.withValues(alpha: 0.2),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppColors.mint : AppColors.textSecondary,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // GLSL Fragment Shader Bio-Plasma Orb
          Center(
            child: BioPlasmaOrb(
              breathPhase: _breathPhase,
              coherence: _coherence,
              pulseImpulse: _pulseRipple,
              size: 232,
              centerLabel: _running
                  ? '$_phaseLabel · ${_phaseRemainingSec.toStringAsFixed(1)}s'
                  : _phaseLabel,
              subLabel: _running
                  ? '$mins:$secs${_targetMinutes > 0 ? ' / $_targetMinutes:00' : ''} · Cycle $activeCycle · ${(_coherence * 100).toStringAsFixed(0)}%'
                  : '${proto.cadenceLabel} · ${(proto.brpm / 60.0).toStringAsFixed(2)} Hz',
            ),
          ),
          const SizedBox(height: 8),

          // Target Duration Presets
          Center(
            child: Wrap(
              spacing: 8,
              children: [2, 3, 5, 0].map((m) {
                final selected = _targetMinutes == m;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(m == 0 ? 'Free' : '${m}m'),
                  selected: selected,
                  onSelected: _running
                      ? null
                      : (_) => setState(() => _targetMinutes = m),
                  selectedColor: AppColors.cyan.withValues(alpha: 0.2),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppColors.cyan : AppColors.textSecondary,
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Smooth Breath Expansion Meter
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _running ? _breathPhase : 0.0,
              minHeight: 4,
              backgroundColor: AppColors.surface,
              valueColor: AlwaysStoppedAnimation<Color>(
                Color.lerp(AppColors.amber, AppColors.mint, _coherence)!,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Live Chest SCG Coupling Toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.sensors, color: AppColors.mint, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chest SCG Coherence Lock',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _liveScgCoupling && _running
                            ? (_noSensorHint
                                ? 'No accelerometer events — enable Calibration Sim in Guide'
                                : _livePlacement == PlacementQuality.tilted
                                    ? 'Phone tilted — place flat on sternum'
                                    : _livePlacement == PlacementQuality.motionArtifact
                                        ? 'Motion detected — keep still on chest'
                                        : _liveBpm > 0
                                            ? 'Live ${_liveBpm.toStringAsFixed(0)} BPM · ${_liveRmssd.toStringAsFixed(0)} ms RMSSD'
                                            : 'Chest locked — acquiring initial beats...')
                            : _liveScgCoupling && _liveBpm > 0
                                ? 'Last ${_liveBpm.toStringAsFixed(0)} BPM · ${_liveRmssd.toStringAsFixed(0)} ms RMSSD'
                                : sim.enabled
                                    ? 'Calibration Sim active — ripples driven by synthetic RSA'
                                    : 'Place phone on sternum to drive orb ripples with live heartbeats',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _liveScgCoupling &&
                                  _running &&
                                  (_livePlacement == PlacementQuality.tilted ||
                                      _livePlacement ==
                                          PlacementQuality.motionArtifact)
                              ? AppColors.amber
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _liveScgCoupling,
                  activeThumbColor: AppColors.mint,
                  onChanged: _running
                      ? null
                      : (v) => setState(() => _liveScgCoupling = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          SizedBox(
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _running ? AppColors.crimson : AppColors.mint,
                foregroundColor: _running ? Colors.white : AppColors.obsidian,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _toggleSession,
              icon: Icon(_running ? Icons.stop_rounded : Icons.spa_outlined),
              label: Text(
                _running ? 'Finish & Save Session' : 'Begin Guided Coherence',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
