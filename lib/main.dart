import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/state/app_providers.dart';
import 'core/theme/app_theme.dart';
import 'features/coherence/coherence_screen.dart';
import 'features/guide/guide_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/pulse_lab/pulse_lab_screen.dart';
import 'features/vault/vault_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: SeismoPulseApp()));
}

class SeismoPulseApp extends ConsumerWidget {
  const SeismoPulseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboardingAsync = ref.watch(onboardingDoneProvider);

    return MaterialApp(
      title: 'SeismoPulse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: onboardingAsync.when(
        loading: () => const Scaffold(
          backgroundColor: AppColors.obsidian,
          body: Center(
            child: CircularProgressIndicator(color: AppColors.mint),
          ),
        ),
        error: (_, _) => const _HomeShell(),
        data: (done) => done ? const _HomeShell() : const OnboardingScreen(),
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _index = 0;

  static const _screens = [
    PulseLabScreen(),
    CoherenceScreen(),
    VaultScreen(),
    GuideScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: List.generate(
          _screens.length,
          (i) => TickerMode(
            enabled: _index == i,
            child: _screens[i],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (idx) => setState(() => _index = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            selectedIcon: Icon(Icons.monitor_heart),
            label: 'Pulse Lab',
          ),
          NavigationDestination(
            icon: Icon(Icons.blur_circular_outlined),
            selectedIcon: Icon(Icons.blur_circular),
            label: 'Coherence',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_special_outlined),
            selectedIcon: Icon(Icons.folder_special),
            label: 'Vault',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: 'Guide',
          ),
        ],
      ),
    );
  }
}
