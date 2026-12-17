import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../dsp/hrv_metrics.dart';
import '../storage/biometric_session.dart';

class SessionExporter {
  const SessionExporter._();

  static String toCsv(List<BiometricSession> sessions) {
    final buf = StringBuffer();
    buf.writeln(
      'id,timestamp_iso,mode,duration_sec,bpm,rmssd_ms,sdnn_ms,pnn50_pct,'
      'lf_hf_ratio,resp_rate_brpm,sqi_pct,coherence_pct,readiness_score,'
      'is_simulated,notes',
    );
    for (final s in sessions) {
      final iso = s.createdAt.toUtc().toIso8601String();
      final escapedNotes = '"${s.notes.replaceAll('"', '""')}"';
      buf.writeln(
        '${s.id ?? ''},$iso,${s.mode.name},${s.durationSec},'
        '${s.bpm.toStringAsFixed(1)},${s.rmssd.toStringAsFixed(1)},'
        '${s.sdnn.toStringAsFixed(1)},${s.pnn50.toStringAsFixed(1)},'
        '${s.lfHf.toStringAsFixed(2)},${s.respRate.toStringAsFixed(1)},'
        '${s.sqi.toStringAsFixed(0)},${(s.coherenceScore * 100).toStringAsFixed(0)},'
        '${s.readinessScore.toStringAsFixed(0)},${s.isSimulated ? 1 : 0},$escapedNotes',
      );
    }
    return buf.toString();
  }

  static String toMarkdownReport(BiometricSession s) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final ibiLine = s.ibiMs.isEmpty
        ? 'N/A'
        : s.ibiMs.take(24).map((e) => e.toStringAsFixed(0)).join(', ');
    final poincare = HrvCalculator.computePoincare(s.ibiMs);
    final hrDisplay =
        s.bpm > 0 ? '${s.bpm.toStringAsFixed(1)} BPM' : 'N/A (Paced Breath)';
    final rmssdDisplay =
        s.rmssd > 0 ? '${s.rmssd.toStringAsFixed(1)} ms' : 'N/A';
    final sdnnDisplay =
        s.sdnn > 0 ? '${s.sdnn.toStringAsFixed(1)} ms' : 'N/A';

    return '''
# SeismoPulse Biometric Session Report

- **Timestamp:** ${fmt.format(s.createdAt)}
- **Capture Mode:** ${s.mode.label}${s.isSimulated ? ' (Calibration Simulation)' : ''}
- **Duration:** ${s.durationSec}s
- **Signal Quality Index (SQI):** ${s.sqi.toStringAsFixed(0)}%

## Core Telemetry

| Metric | Value |
| :--- | :--- |
| Heart Rate | **$hrDisplay** |
| RMSSD (Vagal HRV) | **$rmssdDisplay** |
| SDNN (Total HRV) | **$sdnnDisplay** |
| pNN50 | **${s.pnn50.toStringAsFixed(1)} %** |
| LF / HF Autonomic Ratio | **${s.lfHf.toStringAsFixed(2)}** |
| Respiratory Rate | **${s.respRate > 0 ? '${s.respRate.toStringAsFixed(1)} BrPM' : 'N/A'}** |
| Cardiac Coherence | **${(s.coherenceScore * 100).toStringAsFixed(0)} %** |
| Readiness Index | **${s.readinessScore.toStringAsFixed(0)} / 100** |
${s.ibiMs.length >= 3 ? '| Poincaré SD1 / SD2 | **${poincare.sd1Ms.toStringAsFixed(1)} ms / ${poincare.sd2Ms.toStringAsFixed(1)} ms** |\n' : ''}
## Inter-Beat Intervals (ms)

`$ibiLine`

${s.notes.isNotEmpty ? '## Notes\n\n${s.notes}\n' : ''}
---
*Generated 100% locally by SeismoPulse. For general wellness, fitness, and biofeedback only; not a medical device.*
''';
  }

  static String toAllMarkdownSummary(List<BiometricSession> sessions) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final buf = StringBuffer();
    buf.writeln('# SeismoPulse Biometric Vault Summary');
    buf.writeln();
    buf.writeln('- Total Sessions: **${sessions.length}**');
    buf.writeln('- Generated: ${fmt.format(DateTime.now())}');
    buf.writeln();
    buf.writeln(
      '| Timestamp | Mode | Duration | Heart Rate | RMSSD | SDNN | LF/HF | Resp | SQI | Coherence | Readiness |',
    );
    buf.writeln(
      '| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
    );
    for (final s in sessions) {
      final hr =
          s.bpm > 0 ? '${s.bpm.toStringAsFixed(1)} BPM' : 'N/A (Paced Breath)';
      final rmssd = s.rmssd > 0 ? '${s.rmssd.toStringAsFixed(1)} ms' : 'N/A';
      final sdnn = s.sdnn > 0 ? '${s.sdnn.toStringAsFixed(1)} ms' : 'N/A';
      final resp =
          s.respRate > 0 ? '${s.respRate.toStringAsFixed(1)} BrPM' : 'N/A';
      buf.writeln(
        '| ${fmt.format(s.createdAt)} | ${s.mode.label}${s.isSimulated ? ' (Sim)' : ''} | '
        '${s.durationSec}s | $hr | $rmssd | $sdnn | ${s.lfHf.toStringAsFixed(2)} | '
        '$resp | ${s.sqi.toStringAsFixed(0)}% | ${(s.coherenceScore * 100).toStringAsFixed(0)}% | '
        '${s.readinessScore.toStringAsFixed(0)}/100 |',
      );
    }
    buf.writeln();
    buf.writeln('---');
    buf.writeln(
      '*Generated 100% locally by SeismoPulse. For general wellness, fitness, and biofeedback only; not a medical device.*',
    );
    return buf.toString();
  }

  static Future<void> _shareTempFile({
    required String filename,
    required String contents,
    required String mimeType,
    required String subject,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, filename));
    await file.writeAsString(contents);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: subject,
      ),
    );
  }

  static Future<void> shareCsv(List<BiometricSession> sessions) async {
    final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    await _shareTempFile(
      filename: 'seismopulse_export_$ts.csv',
      contents: toCsv(sessions),
      mimeType: 'text/csv',
      subject: 'SeismoPulse Biometric Vault CSV Export',
    );
  }

  static Future<void> shareAllMarkdown(List<BiometricSession> sessions) async {
    final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    await _shareTempFile(
      filename: 'seismopulse_vault_$ts.md',
      contents: toAllMarkdownSummary(sessions),
      mimeType: 'text/markdown',
      subject: 'SeismoPulse Biometric Vault Markdown Export',
    );
  }

  static Future<void> shareMarkdown(BiometricSession session) async {
    final ts = DateFormat('yyyyMMdd_HHmmss').format(session.createdAt);
    await _shareTempFile(
      filename: 'seismopulse_report_$ts.md',
      contents: toMarkdownReport(session),
      mimeType: 'text/markdown',
      subject: 'SeismoPulse Session Report',
    );
  }
}
