import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seismopulse/core/state/app_providers.dart';
import 'package:seismopulse/core/storage/biometric_session.dart';
import 'package:seismopulse/core/storage/vault_database.dart';
import 'package:seismopulse/features/coherence/coherence_screen.dart';
import 'package:seismopulse/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestOnboardingDone extends OnboardingNotifier {
  _TestOnboardingDone(this.initial);
  final bool initial;

  @override
  Future<bool> build() async => initial;
}

class _InMemoryVaultDatabase extends VaultDatabase {
  final List<BiometricSession> _rows = [];
  int _nextId = 1;

  @override
  Future<BiometricSession> insertSession(BiometricSession session) async {
    final saved = session.copyWith(id: _nextId++);
    _rows.insert(0, saved);
    return saved;
  }

  @override
  Future<List<BiometricSession>> listSessions({int limit = 100}) async {
    return _rows.take(limit).toList();
  }

  @override
  Future<List<BiometricSession>> listRecentDays({int days = 14}) async {
    return List<BiometricSession>.from(_rows);
  }

  @override
  Future<void> updateNotes(int id, String notes) async {
    for (var i = 0; i < _rows.length; i++) {
      if (_rows[i].id == id) {
        _rows[i] = _rows[i].copyWith(notes: notes);
      }
    }
  }

  @override
  Future<void> deleteSession(int id) async {
    _rows.removeWhere((s) => s.id == id);
  }

  @override
  Future<void> clearAll() async {
    _rows.clear();
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('Onboarding flow completes and enters Pulse Lab shell',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final testDb = _InMemoryVaultDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultDatabaseProvider.overrideWithValue(testDb),
        ],
        child: const SeismoPulseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Feel\nEvery Heartbeat'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Acknowledge & Enter Lab'), findsOneWidget);
    await tester.tap(find.text('Acknowledge & Enter Lab'));
    await tester.pumpAndSettle();

    expect(find.text('Pulse Lab'), findsWidgets);
    expect(find.text('Start Scan'), findsOneWidget);
  });

  testWidgets('Navigates all 4 tabs, toggles Calibration Sim, and inspects Vault',
      (tester) async {
    final testDb = _InMemoryVaultDatabase();
    await testDb.insertSession(
      const BiometricSession(
        createdAtMs: 1700000000000,
        mode: CaptureMode.scg,
        durationSec: 30,
        bpm: 64.0,
        rmssd: 47.0,
        sdnn: 51.0,
        pnn50: 22.0,
        lfHf: 1.1,
        respRate: 13.0,
        sqi: 89.0,
        coherenceScore: 0.75,
        readinessScore: 76.0,
        ibiMs: [920, 940, 910, 955, 930],
        waveformPreview: [0.1, 0.4, -0.3, 0.2, 0.5, -0.2],
      ),
    );
    await testDb.insertSession(
      const BiometricSession(
        createdAtMs: 1700000100000,
        mode: CaptureMode.coherence,
        durationSec: 60,
        bpm: 0.0,
        rmssd: 0.0,
        sdnn: 0.0,
        pnn50: 0.0,
        lfHf: 1.0,
        respRate: 5.5,
        sqi: 100.0,
        coherenceScore: 0.88,
        readinessScore: 76.0,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultDatabaseProvider.overrideWithValue(testDb),
          onboardingDoneProvider.overrideWith(() => _TestOnboardingDone(true)),
        ],
        child: const SeismoPulseApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Tab 1: Pulse Lab + live view switcher (Wave / Poincare / IBI)
    expect(find.text('Chest SCG (100 Hz)'), findsOneWidget);
    expect(find.text('Camera PPG'), findsOneWidget);
    await tester.tap(find.text('Poincaré'));
    await tester.pumpAndSettle();
    expect(find.text('POINCARÉ HRV GEOMETRY'), findsOneWidget);
    await tester.tap(find.text('IBI'));
    await tester.pumpAndSettle();
    expect(find.text('BEAT-TO-BEAT IBI TACHOGRAM (RSA)'), findsOneWidget);
    await tester.tap(find.text('Wave'));
    await tester.pumpAndSettle();

    // Tab 2: Coherence Orb + protocol cadence & duration presets
    await tester.tap(find.text('Coherence'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Coherence Orb'), findsOneWidget);
    await tester.ensureVisible(find.text('Begin Guided Coherence'));
    expect(find.text('Begin Guided Coherence'), findsOneWidget);
    expect(find.text('2m'), findsOneWidget);
    expect(find.text('3m'), findsOneWidget);
    await tester.drag(
      find.text('Coherence 6.0 · 6.0 BrPM'),
      const Offset(-320, 0),
    );
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('4-7-8 Parasympathetic · 3.2 BrPM'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('4s In · 7s Hold · 8s Out'), findsOneWidget);

    // Tab 3: Biometric Vault, filter pills, & Poincaré detail sheet
    await tester.tap(find.text('Vault'));
    await tester.pumpAndSettle();
    expect(find.text('Biometric Vault'), findsOneWidget);
    expect(find.text('64 BPM'), findsOneWidget);
    expect(find.text('Paced Breath'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Chest SCG'));
    await tester.pumpAndSettle();
    expect(find.text('64 BPM'), findsOneWidget);
    expect(find.text('Paced Breath'), findsNothing);

    await tester.ensureVisible(find.text('64 BPM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('64 BPM'));
    await tester.pumpAndSettle();
    expect(find.textContaining('POINCARÉ HRV GEOMETRY'), findsOneWidget);
    await tester.tapAt(const Offset(20, 40)); // Dismiss bottom sheet
    await tester.pumpAndSettle();

    // Tab 4: Guide & Calibration Lab
    await tester.tap(find.text('Guide'));
    await tester.pumpAndSettle();
    expect(find.text('DSP Calibration Signal Lab'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Simulated Heart Rate:'), findsOneWidget);

    // Return to Pulse Lab and confirm CALIBRATION SIM badge appears
    await tester.tap(find.text('Pulse Lab'));
    await tester.pumpAndSettle();
    expect(find.text('CALIBRATION SIM'), findsOneWidget);

    // Toggle Camera PPG segment and start/stop simulated scan cleanly
    await tester.tap(find.text('Camera PPG'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Synthetic Optical PPG'), findsOneWidget);

    await tester.ensureVisible(find.text('Start Scan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Scan'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Stop & Save'), findsOneWidget);
    await tester.ensureVisible(find.text('Stop & Save'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Stop & Save'));
    await tester.pumpAndSettle();

    // Navigate to Coherence Orb, enable Chest SCG Coherence Lock, start & stop short session
    await tester.tap(find.text('Coherence'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.ensureVisible(find.byType(Switch).first);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byType(Switch).first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('SIM LOCK'), findsOneWidget);

    await tester.ensureVisible(find.text('Begin Guided Coherence'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Begin Guided Coherence'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Finish & Save Session'), findsOneWidget);
    expect(find.textContaining('Cycle 1'), findsOneWidget);
    await tester.ensureVisible(find.text('Finish & Save Session'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Finish & Save Session'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Begin Guided Coherence'), findsOneWidget);

    await tester.tap(find.text('Pulse Lab'));
    await tester.pumpAndSettle();
  });
}
