import 'dart:math' as math;

import 'biometric_session.dart';

class ReadinessSummary {
  const ReadinessSummary({
    required this.score,
    required this.statusLabel,
    required this.insight,
    required this.baselineRmssd,
    required this.baselineBpm,
    required this.sessionCount,
  });

  final double score;
  final String statusLabel;
  final String insight;
  final double baselineRmssd;
  final double baselineBpm;
  final int sessionCount;
}

/// Computes a 0-100 Readiness & Autonomic Recovery Index from a rolling
/// 14-day local baseline of ln(RMSSD) and Resting BPM Z-scores.
class ReadinessEngine {
  const ReadinessEngine._();

  static ReadinessSummary evaluate({
    required List<BiometricSession> history,
    double? currentRmssd,
    double? currentBpm,
    int? referenceNowMs,
  }) {
    final validHistory = history
        .where((s) => s.rmssd > 1.0 && s.bpm >= 35.0 && s.bpm <= 190.0 && !s.isSimulated)
        .toList();

    // Fall back to all recordings if user is currently exploring with calibration sims
    var pool = validHistory.isNotEmpty
        ? validHistory
        : history.where((s) => s.rmssd > 1.0 && s.bpm >= 35.0).toList();

    pool.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

    // Prefer trailing 14-day window when >= 3 recordings fall inside it
    if (pool.length >= 3) {
      final nowMs = referenceNowMs ?? DateTime.now().millisecondsSinceEpoch;
      final cutoffMs = nowMs - const Duration(days: 14).inMilliseconds;
      final recent14d = pool.where((s) => s.createdAtMs >= cutoffMs).toList();
      if (recent14d.length >= 3) {
        pool = recent14d;
      }
    }

    if (pool.isEmpty && (currentRmssd == null || currentBpm == null)) {
      return const ReadinessSummary(
        score: 0,
        statusLabel: 'Calibrating',
        insight:
            'Record your first Chest SCG or Optical PPG session to initialize your local baseline.',
        baselineRmssd: 0,
        baselineBpm: 0,
        sessionCount: 0,
      );
    }

    final latestRmssd = currentRmssd ?? pool.first.rmssd;
    final latestBpm = currentBpm ?? pool.first.bpm;

    if (pool.length < 3) {
      final normScore = _absoluteHeuristicScore(latestRmssd, latestBpm);
      return ReadinessSummary(
        score: normScore,
        statusLabel: _labelForScore(normScore),
        insight:
            'Building 14-day personal baseline (${pool.length}/3 sessions logged). Keep measuring under calm resting conditions.',
        baselineRmssd: latestRmssd,
        baselineBpm: latestBpm,
        sessionCount: pool.length,
      );
    }

    final lnValues = pool.map((s) => math.log(s.rmssd.clamp(2.0, 250.0))).toList();
    final bpmValues = pool.map((s) => s.bpm).toList();

    final meanLn = _mean(lnValues);
    final stdLn = math.max(0.18, _std(lnValues, meanLn));
    final meanBpm = _mean(bpmValues);
    final stdBpm = math.max(4.0, _std(bpmValues, meanBpm));

    final zRmssd = (math.log(latestRmssd.clamp(2.0, 250.0)) - meanLn) / stdLn;
    final zBpm = (meanBpm - latestBpm) / stdBpm; // Lower resting BPM -> positive recovery

    final compositeZ = (zRmssd * 0.68 + zBpm * 0.32).clamp(-2.5, 2.5);
    final score = (72.0 + compositeZ * 14.0).clamp(15.0, 99.0);
    final baselineRmssd = math.exp(meanLn);

    final insight = switch (_labelForScore(score)) {
      'Primed' =>
        'Vagal tone is elevated above your 14-day baseline (${baselineRmssd.toStringAsFixed(0)} ms). Strong recovery readiness.',
      'Balanced' =>
        'Autonomic balance tracks tightly with your 14-day baseline (${baselineRmssd.toStringAsFixed(0)} ms RMSSD).',
      'Recovering' =>
        'HRV sits slightly below your baseline. A 5-minute 0.1 Hz Coherence Breath session can help downshift strain.',
      _ =>
        'Elevated sympathetic tone vs. baseline. Prioritize rest, hydration, and slow-paced breathing.',
    };

    return ReadinessSummary(
      score: score,
      statusLabel: _labelForScore(score),
      insight: insight,
      baselineRmssd: baselineRmssd,
      baselineBpm: meanBpm,
      sessionCount: pool.length,
    );
  }

  static double _absoluteHeuristicScore(double rmssd, double bpm) {
    final rmssdPart = ((rmssd - 15.0) / 65.0).clamp(0.0, 1.0) * 65.0;
    final bpmPart = ((95.0 - bpm) / 40.0).clamp(0.0, 1.0) * 35.0;
    return (rmssdPart + bpmPart).clamp(20.0, 98.0);
  }

  static String _labelForScore(double score) {
    if (score >= 82) return 'Primed';
    if (score >= 62) return 'Balanced';
    if (score >= 42) return 'Recovering';
    return 'High Strain';
  }

  static double _mean(List<double> values) {
    var sum = 0.0;
    for (final v in values) {
      sum += v;
    }
    return sum / values.length;
  }

  static double _std(List<double> values, double mean) {
    if (values.length < 2) return 0.0;
    var sq = 0.0;
    for (final v in values) {
      final d = v - mean;
      sq += d * d;
    }
    return math.sqrt(sq / (values.length - 1));
  }
}
