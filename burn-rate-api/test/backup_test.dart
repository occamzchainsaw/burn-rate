import 'dart:io';

import 'package:burn_rate_api/burn_rate_api.dart';
import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late Database db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('burn_rate_backup_test_');
    db = openDatabase('${dir.path}/burn_rate.db');
  });

  tearDown(() async {
    db.close();
    await dir.delete(recursive: true);
  });

  Directory backups() => Directory('${dir.path}/backups');
  List<String> names() =>
      [for (final f in backups().listSync()) f.uri.pathSegments.last]..sort();

  test('writes a complete copy of the database', () async {
    await SqliteCategoryRepository(
      db,
    ).create(const CategoryInput(name: 'Food', type: TransactionType.expense));

    backUpDaily(db, backups(), today: DateTime(2026, 11, 27));

    expect(names(), ['burn_rate-2026-11-27.db']);
    final copy = openDatabase('${backups().path}/burn_rate-2026-11-27.db');
    addTearDown(copy.close);
    final categories = await SqliteCategoryRepository(copy).list();
    expect(categories.single.name, 'Food');
  });

  test('keeps the first backup of a day', () {
    backUpDaily(db, backups(), today: DateTime(2026, 11, 27));
    final file = File('${backups().path}/burn_rate-2026-11-27.db');
    final written = file.lastModifiedSync();

    backUpDaily(db, backups(), today: DateTime(2026, 11, 27, 23));

    expect(file.lastModifiedSync(), written);
    expect(names(), hasLength(1));
  });

  test('replaces an interrupted backup', () {
    backups().createSync();
    File('${backups().path}/burn_rate-2026-11-27.db.partial')
        .writeAsStringSync('cut off');

    backUpDaily(db, backups(), today: DateTime(2026, 11, 27));

    expect(names(), ['burn_rate-2026-11-27.db']);
  });

  test('deletes only its own backups beyond the limit, oldest first', () {
    backups().createSync();
    File('${backups().path}/mine.db').writeAsStringSync('unrelated');

    for (var day = 1; day <= 5; day++) {
      backUpDaily(db, backups(), today: DateTime(2026, 11, day), keep: 3);
    }

    expect(names(), [
      'burn_rate-2026-11-03.db',
      'burn_rate-2026-11-04.db',
      'burn_rate-2026-11-05.db',
      'mine.db',
    ]);
  });
}
