import 'dart:async';
import 'dart:io';

import 'package:burn_rate_api/burn_rate_api.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sqlite3/sqlite3.dart';

Future<void> main() async {
  final env = Platform.environment;

  final apiKey = env['BURN_RATE_API_KEY'];
  if (apiKey == null || apiKey.length < 32) {
    stderr.writeln('BURN_RATE_API_KEY must be set to at least 32 characters');
    exit(1);
  }

  final backups = switch (env['BURN_RATE_BACKUP_DIR']) {
    null => null,
    final path => Directory(path),
  };
  final db = openDatabase(
    env['BURN_RATE_DB'] ?? 'burn_rate.db',
    backups: backups,
  );
  if (backups != null) {
    _backUp(db, backups);
    Timer.periodic(const Duration(hours: 1), (_) => _backUp(db, backups));
  }

  final handler = buildHandler(
    SqliteTransactionRepository(db),
    SqliteCategoryRepository(db),
    readSyncState: () => readSyncState(db),
    apiKey: apiKey,
  );
  final port = int.parse(env['PORT'] ?? '8080');

  final server = await shelf_io.serve(handler, InternetAddress.anyIPv4, port);
  server.autoCompress = true;

  Future<void> stop(ProcessSignal signal) async {
    await server.close();
    db.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(stop);
  // A container's main process ignores SIGTERM unless it handles it.
  if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(stop);

  final version = env['BURN_RATE_VERSION'] ?? 'development';
  print(
    'Burn Rate $version. '
    'Listening on http://${server.address.address}:${server.port}',
  );
}

/// A failed backup must not take the server down.
void _backUp(Database db, Directory directory) {
  try {
    backUpDaily(db, directory, today: DateTime.now());
  } on Exception catch (e) {
    stderr.writeln('Backup failed: $e');
  }
}
