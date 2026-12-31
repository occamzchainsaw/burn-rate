import 'dart:io';

import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';

final _backupName = RegExp(r'^burn_rate-\d{4}-\d{2}-\d{2}\.db$');

/// Writes a backup of [db] named after [today] into [directory], unless that
/// day already has one, and deletes the oldest backups beyond [keep].
void backUpDaily(
  Database db,
  Directory directory, {
  required DateTime today,
  int keep = 30,
}) {
  directory.createSync(recursive: true);

  final target = File('${directory.path}/burn_rate-${formatDate(today)}.db');
  if (target.existsSync()) return;

  // Written under another name first, so an interrupted backup never counts.
  final partial = File('${target.path}.partial');
  if (partial.existsSync()) partial.deleteSync();
  db.execute('VACUUM INTO ?', [partial.path]);
  partial.renameSync(target.path);

  final backups = [
    for (final file in directory.listSync().whereType<File>())
      if (_backupName.hasMatch(file.uri.pathSegments.last)) file,
  ]..sort((a, b) => b.path.compareTo(a.path));
  for (final old in backups.skip(keep)) {
    old.deleteSync();
  }
}
