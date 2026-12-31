import 'package:sqlite3/sqlite3.dart';

/// Identifies what a database holds: the same id and revision always mean the
/// same data.
class SyncState {
  const SyncState(this.databaseId, this.revision);

  /// Made when the database is created
  final String databaseId;

  /// Goes up with every write
  final int revision;
}

SyncState readSyncState(Database db) {
  final row = db.select('SELECT * FROM sync_state').single;
  return SyncState(row['database_id'] as String, row['revision'] as int);
}
