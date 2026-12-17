import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import '../../core/theme/app_theme.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  int _page = 0;

  static const _slides = [
    _SlideData(
      icon: Icons.monitor_heart_outlined,
      accent: AppColors.mint,
      badge: 'CHEST SEISMOCARDIOGRAPHY',
      title: 'Your Phone Can Feel\nEvery Heartbeat',
      body:
          'Lay your phone flat on your sternum while resting supine. Its 100 Hz MEMS accelerometer detects the tiny mechanical shockwaves of heart valves and chest-wall breathing — with zero wearables and zero camera.',
    ),
    _SlideData(
      icon: Icons.camera_outlined,
      accent: AppColors.cyan,
      badge: 'OPTICAL PPG + FFT LAB',
      title: 'Clinical-Grade HRV\n& Spectral Balance',
      body:
          'Cover the rear lens and flash lightly with your fingertip to capture pulsatile blood volume absorption. SeismoPulse computes RMSSD, SDNN, pNN50, Respiratory Rate, and LF/HF FFT power locally.',
    ),
    _SlideData(
      icon: Icons.shield_outlined,
      accent: AppColors.violet,
      badge: '100% OFFLINE · ZERO SUBSCRIPTION',
      title: 'Zero Cloud. Zero Ads.\nWellness Disclaimer',
      body:
          'Every waveform and session stays inside your phone\'s private SQLite vault. SeismoPulse is designed strictly for general wellness, fitness, and biofeedback — it is not a medical device or diagnostic tool.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _slides.length - 1;
    final slide = _slides[_page];

    return Scaffold(
      backgroundColor: AppColors.obsidian,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: AppColors.mint,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'SeismoPulse',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (!isLast)
                    TextButton(
                      onPressed: () => _pageController.animateToPage(
                        _slides.length - 1,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      ),
                      child: const Text('Skip'),
                    ),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (idx) => setState(() => _page = idx),
                  itemBuilder: (_, index) {
                    final s = _slides[index];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: s.accent.withValues(alpha: 0.12),
                            border: Border.all(
                              color: s.accent.withValues(alpha: 0.45),
                              width: 1.5,
                            ),
                          ),
                          child: Icon(s.icon, size: 50, color: s.accent),
                        ),
                        const SizedBox(height: 28),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: s.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            s.badge,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: s.accent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            height: 1.18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_slides.length, (idx) {
                  final active = idx == _page;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active ? slide.accent : AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: slide.accent,
                    foregroundColor: AppColors.obsidian,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    if (!isLast) {
                      await _pageController.nextPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      );
                    } else {
                      await ref
                          .read(onboardingDoneProvider.notifier)
                          .completeOnboarding();
                    }
                  },
                  child: Text(
                    isLast ? 'Acknowledge & Enter Lab' : 'Continue',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideData {
  const _SlideData({
    required this.icon,
    required this.accent,
    required this.badge,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color accent;
  final String badge;
  final String title;
  final String body;
}
