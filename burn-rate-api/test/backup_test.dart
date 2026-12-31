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

  group('an older database', () {
    const path = '/older.db';

    // Schema 2 is what schema 3 starts from.
    void makeOlder() {
      final older = sqlite3.open('${dir.path}$path');
      older.execute('''
        CREATE TABLE categories (id TEXT, name TEXT, type TEXT);
        CREATE TABLE transactions (id TEXT);
        INSERT INTO categories VALUES ('a', 'Food', 'expense');
        PRAGMA user_version = 2;
      ''');
      older.close();
    }

    test('is copied before it is brought up to date', () {
      makeOlder();
      final upgraded = openDatabase('${dir.path}$path', backups: backups());
      addTearDown(upgraded.close);
      expect(upgraded.userVersion, schemaVersion);

      expect(names(), ['burn_rate-schema-2.db']);
      final copy = sqlite3.open('${backups().path}/burn_rate-schema-2.db');
      addTearDown(copy.close);
      expect(copy.userVersion, 2);
      expect(copy.select('SELECT name FROM categories').single['name'], 'Food');
    });

    test('stays as it is when the copy fails', () {
      makeOlder();
      final notADirectory = File('${dir.path}/file')..createSync();
      expect(
        () => openDatabase(
          '${dir.path}$path',
          backups: Directory(notADirectory.path),
        ),
        throwsA(isA<FileSystemException>()),
      );
      final untouched = sqlite3.open('${dir.path}$path');
      addTearDown(untouched.close);
      expect(untouched.userVersion, 2);
    });
  });

  test('a new or current database needs no copy', () {
    openDatabase('${dir.path}/new.db', backups: backups()).close();
    openDatabase('${dir.path}/new.db', backups: backups()).close();
    expect(backups().existsSync(), isFalse);
  });

  test('a database from a newer server is refused', () {
    db.execute('PRAGMA user_version = ${schemaVersion + 1}');
    expect(() => openDatabase('${dir.path}/burn_rate.db'), throwsStateError);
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
