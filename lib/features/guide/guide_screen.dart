import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import '../../core/theme/app_theme.dart';

class GuideScreen extends ConsumerWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sim = ref.watch(calibrationSimProvider);
    final simNotifier = ref.read(calibrationSimProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Physics & Calibration',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Calibration Simulator Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: sim.enabled
                    ? AppColors.amber.withValues(alpha: 0.6)
                    : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.science_outlined, color: AppColors.amber),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DSP Calibration Signal Lab',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Feed synthetic 100 Hz SCG / 30 Hz PPG signals to verify DSP pipelines on any emulator or desk.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: sim.enabled,
                      activeThumbColor: AppColors.amber,
                      onChanged: simNotifier.setEnabled,
                    ),
                  ],
                ),
                if (sim.enabled) ...[
                  const Divider(height: 22),
                  Text(
                    'Simulated Heart Rate: ${sim.heartRateBpm.round()} BPM',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  Slider(
                    value: sim.heartRateBpm,
                    min: 48,
                    max: 125,
                    divisions: 77,
                    activeColor: AppColors.mint,
                    onChanged: simNotifier.setHeartRate,
                  ),
                  Text(
                    'Simulated Respiration: ${sim.respRateBrpm.round()} BrPM',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  Slider(
                    value: sim.respRateBrpm,
                    min: 6,
                    max: 24,
                    divisions: 18,
                    activeColor: AppColors.cyan,
                    onChanged: simNotifier.setRespRate,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _InfoCard(
            accent: AppColors.mint,
            icon: Icons.sensors_rounded,
            title: 'How Chest Seismocardiography (SCG) Works',
            bullets: const [
              'Lie flat on your back (supine) and rest the phone screen-up on your lower sternum (mid-chest).',
              'Every cardiac contraction sends ~1–20 Hz micro-accelerations (aortic valve opening AO & closure AC) through your ribcage.',
              'SeismoPulse resamples the MEMS accelerometer to a uniform 100 Hz grid and separates cardiac impulses from 0.10–0.55 Hz chest-wall breathing.',
              'Keep still for 25–45 seconds; thick winter coats or handheld movement add mechanical noise.',
            ],
          ),
          const SizedBox(height: 12),
          _InfoCard(
            accent: AppColors.cyan,
            icon: Icons.camera_alt_outlined,
            title: 'How Optical Camera PPG Works',
            bullets: const [
              'Rest your index fingertip gently over BOTH the rear main camera lens and the LED flash — do not press hard (excess pressure blanches capillaries).',
              'Hemoglobin absorbs green/red light proportionally to arterial blood volume pulses.',
              'SeismoPulse extracts center-ROI mean intensities at 30 Hz, applies a 4th-order Butterworth bandpass (0.65–4.0 Hz), and refines peaks parabolically for millisecond HRV accuracy.',
            ],
          ),
          const SizedBox(height: 12),
          _InfoCard(
            accent: AppColors.violet,
            icon: Icons.analytics_outlined,
            title: 'HRV & Autonomic Telemetry Glossary',
            bullets: const [
              'RMSSD (ms): Root Mean Square of Successive Differences — primary beat-to-beat marker of parasympathetic (vagal) tone.',
              'SDNN (ms): Overall beat-to-beat variability across the session.',
              'LF / HF Ratio: Spectral ratio of Low-Frequency (0.04–0.15 Hz) to High-Frequency (0.15–0.40 Hz) IBI oscillations via FFT.',
              '0.1 Hz Coherence: Synchronizing breath at ~6 breaths/min amplifies respiratory sinus arrhythmia (RSA) into a smooth resonant sine wave.',
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.crimson.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.crimson.withValues(alpha: 0.35),
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.health_and_safety_outlined,
                        color: AppColors.crimson, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Non-Medical Wellness Disclaimer',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.crimson,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  'SeismoPulse is an offline wellness, fitness, and biofeedback instrument. It is NOT a medical device and must NOT be used to diagnose, treat, cure, or prevent any disease or arrhythmia. All data remains 100% locally on your device.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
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

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.accent,
    required this.icon,
    required this.title,
    required this.bullets,
  });

  final Color accent;
  final IconData icon;
  final String title;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: accent, fontSize: 14)),
                  Expanded(
                    child: Text(
                      b,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppColors.textSecondary,
                      ),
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
