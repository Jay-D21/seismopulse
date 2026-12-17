import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'biometric_session.dart';

class VaultDatabase {
  VaultDatabase({
    DatabaseFactory? factoryOverride,
    String? pathOverride,
  })  : _factoryOverride = factoryOverride,
        _pathOverride = pathOverride;

  final DatabaseFactory? _factoryOverride;
  final String? _pathOverride;

  Database? _db;

  static const _dbName = 'seismopulse_vault.db';
  static const _table = 'sessions';

  Future<Database> _open() async {
    if (_db != null && _db!.isOpen) return _db!;
    final factory = _factoryOverride ?? databaseFactory;
    final dbPath = _pathOverride ?? p.join(await getDatabasesPath(), _dbName);

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_table (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              created_at INTEGER NOT NULL,
              mode TEXT NOT NULL,
              duration_sec INTEGER NOT NULL,
              bpm REAL NOT NULL,
              rmssd REAL NOT NULL,
              sdnn REAL NOT NULL,
              pnn50 REAL NOT NULL,
              lf_hf REAL NOT NULL,
              resp_rate REAL NOT NULL,
              sqi REAL NOT NULL,
              coherence_score REAL NOT NULL,
              readiness_score REAL NOT NULL,
              is_simulated INTEGER NOT NULL DEFAULT 0,
              notes TEXT NOT NULL DEFAULT '',
              ibi_json TEXT NOT NULL,
              waveform_json TEXT NOT NULL
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_sessions_created_at ON $_table (created_at DESC)',
          );
        },
      ),
    );
    return _db!;
  }

  Future<BiometricSession> insertSession(BiometricSession session) async {
    final db = await _open();
    final id = await db.insert(_table, session.toMap());
    return session.copyWith(id: id);
  }

  Future<List<BiometricSession>> listSessions({int limit = 100}) async {
    final db = await _open();
    final rows = await db.query(
      _table,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(BiometricSession.fromMap).toList();
  }

  Future<List<BiometricSession>> listRecentDays({int days = 14}) async {
    final db = await _open();
    final cutoff =
        DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final rows = await db.query(
      _table,
      where: 'created_at >= ?',
      whereArgs: [cutoff],
      orderBy: 'created_at DESC',
    );
    return rows.map(BiometricSession.fromMap).toList();
  }

  Future<void> updateNotes(int id, String notes) async {
    final db = await _open();
    await db.update(
      _table,
      {'notes': notes},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteSession(int id) async {
    final db = await _open();
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAll() async {
    final db = await _open();
    await db.delete(_table);
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
