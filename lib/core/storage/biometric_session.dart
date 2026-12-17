import 'dart:convert';

enum CaptureMode {
  scg,
  ppg,
  coherence;

  String get label => switch (this) {
        CaptureMode.scg => 'Chest SCG',
        CaptureMode.ppg => 'Optical PPG',
        CaptureMode.coherence => 'Coherence',
      };

  String get shortTag => switch (this) {
        CaptureMode.scg => 'SCG',
        CaptureMode.ppg => 'PPG',
        CaptureMode.coherence => 'COH',
      };

  static CaptureMode fromWire(String raw) {
    return CaptureMode.values.firstWhere(
      (m) => m.name == raw,
      orElse: () => CaptureMode.scg,
    );
  }
}

class BiometricSession {
  const BiometricSession({
    this.id,
    required this.createdAtMs,
    required this.mode,
    required this.durationSec,
    required this.bpm,
    required this.rmssd,
    required this.sdnn,
    required this.pnn50,
    required this.lfHf,
    required this.respRate,
    required this.sqi,
    required this.coherenceScore,
    required this.readinessScore,
    this.isSimulated = false,
    this.notes = '',
    this.ibiMs = const [],
    this.waveformPreview = const [],
  });

  final int? id;
  final int createdAtMs;
  final CaptureMode mode;
  final int durationSec;
  final double bpm;
  final double rmssd;
  final double sdnn;
  final double pnn50;
  final double lfHf;
  final double respRate;
  final double sqi;
  final double coherenceScore;
  final double readinessScore;
  final bool isSimulated;
  final String notes;
  final List<double> ibiMs;
  final List<double> waveformPreview;

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(createdAtMs);

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'created_at': createdAtMs,
      'mode': mode.name,
      'duration_sec': durationSec,
      'bpm': bpm,
      'rmssd': rmssd,
      'sdnn': sdnn,
      'pnn50': pnn50,
      'lf_hf': lfHf,
      'resp_rate': respRate,
      'sqi': sqi,
      'coherence_score': coherenceScore,
      'readiness_score': readinessScore,
      'is_simulated': isSimulated ? 1 : 0,
      'notes': notes,
      'ibi_json': jsonEncode(ibiMs),
      'waveform_json': jsonEncode(waveformPreview),
    };
  }

  factory BiometricSession.fromMap(Map<String, Object?> map) {
    List<double> decodeList(Object? raw) {
      if (raw is! String || raw.isEmpty) return const [];
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => (e as num).toDouble()).toList();
        }
      } catch (_) {}
      return const [];
    }

    return BiometricSession(
      id: map['id'] as int?,
      createdAtMs: (map['created_at'] as num).toInt(),
      mode: CaptureMode.fromWire(map['mode'] as String? ?? 'scg'),
      durationSec: (map['duration_sec'] as num).toInt(),
      bpm: (map['bpm'] as num).toDouble(),
      rmssd: (map['rmssd'] as num).toDouble(),
      sdnn: (map['sdnn'] as num).toDouble(),
      pnn50: (map['pnn50'] as num).toDouble(),
      lfHf: (map['lf_hf'] as num).toDouble(),
      respRate: (map['resp_rate'] as num).toDouble(),
      sqi: (map['sqi'] as num).toDouble(),
      coherenceScore: (map['coherence_score'] as num).toDouble(),
      readinessScore: (map['readiness_score'] as num).toDouble(),
      isSimulated: ((map['is_simulated'] as num?)?.toInt() ?? 0) == 1,
      notes: map['notes'] as String? ?? '',
      ibiMs: decodeList(map['ibi_json']),
      waveformPreview: decodeList(map['waveform_json']),
    );
  }

  BiometricSession copyWith({
    int? id,
    String? notes,
    double? readinessScore,
  }) {
    return BiometricSession(
      id: id ?? this.id,
      createdAtMs: createdAtMs,
      mode: mode,
      durationSec: durationSec,
      bpm: bpm,
      rmssd: rmssd,
      sdnn: sdnn,
      pnn50: pnn50,
      lfHf: lfHf,
      respRate: respRate,
      sqi: sqi,
      coherenceScore: coherenceScore,
      readinessScore: readinessScore ?? this.readinessScore,
      isSimulated: isSimulated,
      notes: notes ?? this.notes,
      ibiMs: ibiMs,
      waveformPreview: waveformPreview,
    );
  }
}
