import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:seismopulse/core/export/session_exporter.dart';
import 'package:seismopulse/core/storage/biometric_session.dart';
import 'package:seismopulse/core/storage/readiness_engine.dart';
import 'package:seismopulse/core/storage/vault_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('VaultDatabase SQLite Persistence', () {
    late Directory tempDir;
    late VaultDatabase db;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('seismopulse_vault_test_');
      db = VaultDatabase(
        factoryOverride: databaseFactoryFfi,
        pathOverride: p.join(tempDir.path, 'test_vault.db'),
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('inserts, queries descending, updates notes, and deletes sessions', () async {
      final s1 = await db.insertSession(
        const BiometricSession(
          createdAtMs: 1000000,
          mode: CaptureMode.scg,
          durationSec: 30,
          bpm: 64.5,
          rmssd: 48.2,
          sdnn: 52.0,
          pnn50: 24.0,
          lfHf: 1.15,
          respRate: 13.5,
          sqi: 86.0,
          coherenceScore: 0.72,
          readinessScore: 78.0,
          ibiMs: [920, 935, 910],
          waveformPreview: [0.1, -0.2, 0.4],
        ),
      );

      final s2 = await db.insertSession(
        const BiometricSession(
          createdAtMs: 2000000,
          mode: CaptureMode.ppg,
          durationSec: 45,
          bpm: 61.0,
          rmssd: 58.0,
          sdnn: 60.0,
          pnn50: 32.0,
          lfHf: 0.9,
          respRate: 12.0,
          sqi: 92.0,
          coherenceScore: 0.81,
          readinessScore: 84.0,
        ),
      );

      expect(s1.id, isNotNull);
      expect(s2.id, isNotNull);

      final listed = await db.listSessions();
      expect(listed.length, 2);
      expect(listed.first.mode, CaptureMode.ppg);
      expect(listed.last.ibiMs, [920.0, 935.0, 910.0]);

      await db.updateNotes(s2.id!, 'Morning rest before coffee');
      final updated = await db.listSessions();
      expect(updated.first.notes, 'Morning rest before coffee');

      await db.deleteSession(s1.id!);
      expect((await db.listSessions()).length, 1);

      await db.clearAll();
      expect(await db.listSessions(), isEmpty);
    });
  });

  group('ReadinessEngine & SessionExporter', () {
    test('evaluates calibrating, primed, and strained readiness states', () {
      final empty = ReadinessEngine.evaluate(history: const []);
      expect(empty.score, 0);
      expect(empty.statusLabel, 'Calibrating');

      final baseline = List.generate(
        5,
        (i) => BiometricSession(
          createdAtMs: 1000 + i,
          mode: CaptureMode.scg,
          durationSec: 30,
          bpm: 66.0,
          rmssd: 42.0,
          sdnn: 45.0,
          pnn50: 20.0,
          lfHf: 1.2,
          respRate: 14.0,
          sqi: 85.0,
          coherenceScore: 0.6,
          readinessScore: 72.0,
        ),
      );

      final primed = ReadinessEngine.evaluate(
        history: baseline,
        currentRmssd: 68.0,
        currentBpm: 58.0,
      );
      expect(primed.score, greaterThan(82));
      expect(primed.statusLabel, 'Primed');

      final strained = ReadinessEngine.evaluate(
        history: baseline,
        currentRmssd: 22.0,
        currentBpm: 80.0,
      );
      expect(strained.score, lessThan(50));
    });

    test('exports escaped CSV and Markdown reports cleanly', () {
      const session = BiometricSession(
        id: 7,
        createdAtMs: 1700000000000,
        mode: CaptureMode.scg,
        durationSec: 30,
        bpm: 65.0,
        rmssd: 45.5,
        sdnn: 50.1,
        pnn50: 21.0,
        lfHf: 1.12,
        respRate: 13.0,
        sqi: 88.0,
        coherenceScore: 0.74,
        readinessScore: 79.0,
        notes: 'Post "sprint", calm',
        ibiMs: [920, 915, 930],
      );

      final csv = SessionExporter.toCsv([session]);
      expect(csv, contains('timestamp_iso,mode,duration_sec'));
      expect(csv, contains('"Post ""sprint"", calm"'));

      final md = SessionExporter.toMarkdownReport(session);
      expect(md, contains('# SeismoPulse Biometric Session Report'));
      expect(md, contains('65.0 BPM'));
      expect(md, contains('45.5 ms'));
      expect(md, contains('Poincaré SD1 / SD2'));

      const paced = BiometricSession(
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
        readinessScore: 75.0,
      );
      final pacedMd = SessionExporter.toMarkdownReport(paced);
      expect(pacedMd, contains('N/A (Paced Breath)'));

      final allMd = SessionExporter.toAllMarkdownSummary([session, paced]);
      expect(allMd, contains('Total Sessions: **2**'));
      expect(allMd, contains('65.0 BPM'));
      expect(allMd, contains('N/A (Paced Breath)'));
    });

    test('ReadinessEngine prioritizes trailing 14-day window and ignores paced-only entries', () {
      const nowMs = 1750000000000;
      const dayMs = 86400000;
      final history = [
        // Recent 14 days: baseline ~50 ms RMSSD, 60 BPM
        for (var i = 0; i < 4; i++)
          BiometricSession(
            createdAtMs: nowMs - i * dayMs,
            mode: CaptureMode.scg,
            durationSec: 30,
            bpm: 60.0,
            rmssd: 50.0,
            sdnn: 52.0,
            pnn50: 25.0,
            lfHf: 1.0,
            respRate: 12.0,
            sqi: 88.0,
            coherenceScore: 0.7,
            readinessScore: 72.0,
          ),
        // Stale 30-day-old outlier that should be excluded from 14-day baseline
        const BiometricSession(
          createdAtMs: nowMs - 30 * dayMs,
          mode: CaptureMode.ppg,
          durationSec: 30,
          bpm: 98.0,
          rmssd: 12.0,
          sdnn: 18.0,
          pnn50: 2.0,
          lfHf: 3.8,
          respRate: 18.0,
          sqi: 75.0,
          coherenceScore: 0.3,
          readinessScore: 30.0,
        ),
        // Paced-only coherence entry (bpm == 0)
        const BiometricSession(
          createdAtMs: nowMs - 1000,
          mode: CaptureMode.coherence,
          durationSec: 120,
          bpm: 0.0,
          rmssd: 0.0,
          sdnn: 0.0,
          pnn50: 0.0,
          lfHf: 1.0,
          respRate: 5.5,
          sqi: 100.0,
          coherenceScore: 0.9,
          readinessScore: 75.0,
        ),
      ];

      final summary = ReadinessEngine.evaluate(
        history: history,
        referenceNowMs: nowMs,
      );
      expect(summary.sessionCount, 4);
      expect(summary.baselineRmssd, closeTo(50.0, 0.5));
      expect(summary.baselineBpm, closeTo(60.0, 0.5));
    });
  });
}
