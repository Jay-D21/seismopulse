import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/biometric_session.dart';
import '../storage/readiness_engine.dart';
import '../storage/vault_database.dart';

final vaultDatabaseProvider = Provider<VaultDatabase>((ref) {
  final db = VaultDatabase();
  ref.onDispose(db.close);
  return db;
});

class VaultSessionsNotifier extends AsyncNotifier<List<BiometricSession>> {
  @override
  Future<List<BiometricSession>> build() async {
    final db = ref.watch(vaultDatabaseProvider);
    return db.listSessions(limit: 120);
  }

  Future<BiometricSession> saveSession(BiometricSession session) async {
    final db = ref.read(vaultDatabaseProvider);
    final current = state.asData?.value ?? await future;
    final readiness = ReadinessEngine.evaluate(
      history: current,
      currentRmssd: session.rmssd,
      currentBpm: session.bpm,
    );
    final enriched = session.copyWith(readinessScore: readiness.score);
    final inserted = await db.insertSession(enriched);
    state = AsyncData([inserted, ...current]);
    return inserted;
  }

  Future<void> updateNotes(int id, String notes) async {
    final db = ref.read(vaultDatabaseProvider);
    await db.updateNotes(id, notes);
    final current = state.asData?.value ?? const <BiometricSession>[];
    state = AsyncData([
      for (final s in current)
        if (s.id == id) s.copyWith(notes: notes) else s,
    ]);
  }

  Future<void> deleteSession(int id) async {
    final db = ref.read(vaultDatabaseProvider);
    await db.deleteSession(id);
    final current = state.asData?.value ?? const <BiometricSession>[];
    state = AsyncData(current.where((s) => s.id != id).toList());
  }

  Future<void> clearAll() async {
    final db = ref.read(vaultDatabaseProvider);
    await db.clearAll();
    state = const AsyncData([]);
  }
}

final vaultSessionsProvider =
    AsyncNotifierProvider<VaultSessionsNotifier, List<BiometricSession>>(
  VaultSessionsNotifier.new,
);

final readinessSummaryProvider = Provider<ReadinessSummary>((ref) {
  final sessionsAsync = ref.watch(vaultSessionsProvider);
  final sessions = sessionsAsync.asData?.value ?? const <BiometricSession>[];
  return ReadinessEngine.evaluate(history: sessions);
});

class CalibrationSimConfig {
  const CalibrationSimConfig({
    this.enabled = false,
    this.heartRateBpm = 66.0,
    this.respRateBrpm = 12.0,
  });

  final bool enabled;
  final double heartRateBpm;
  final double respRateBrpm;

  CalibrationSimConfig copyWith({
    bool? enabled,
    double? heartRateBpm,
    double? respRateBrpm,
  }) {
    return CalibrationSimConfig(
      enabled: enabled ?? this.enabled,
      heartRateBpm: heartRateBpm ?? this.heartRateBpm,
      respRateBrpm: respRateBrpm ?? this.respRateBrpm,
    );
  }
}

class CalibrationSimNotifier extends Notifier<CalibrationSimConfig> {
  @override
  CalibrationSimConfig build() => const CalibrationSimConfig();

  void setEnabled(bool enabled) {
    state = state.copyWith(enabled: enabled);
  }

  void setHeartRate(double bpm) {
    state = state.copyWith(heartRateBpm: bpm.clamp(45.0, 140.0));
  }

  void setRespRate(double brpm) {
    state = state.copyWith(respRateBrpm: brpm.clamp(6.0, 26.0));
  }
}

final calibrationSimProvider =
    NotifierProvider<CalibrationSimNotifier, CalibrationSimConfig>(
  CalibrationSimNotifier.new,
);

class OnboardingNotifier extends AsyncNotifier<bool> {
  static const _key = 'seismopulse_onboarding_done_v1';

  @override
  Future<bool> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
    state = const AsyncData(true);
  }
}

final onboardingDoneProvider =
    AsyncNotifierProvider<OnboardingNotifier, bool>(OnboardingNotifier.new);
