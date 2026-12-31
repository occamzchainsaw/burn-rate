import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import 'backup.dart';

/// The user_version after the last step of [_migrate]
const schemaVersion = 3;

/// Opens or creates the database and brings an older one up to date. Before
/// that, a copy of the older one goes to [backups].
Database openDatabase(String path, {Directory? backups}) {
  final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
  final version = db.userVersion;
  if (version > schemaVersion) {
    db.close();
    throw StateError(
      'The database is from a newer version of the server (schema $version, '
      'this server knows $schemaVersion)',
    );
  }
  if (backups != null && version > 0 && version < schemaVersion) {
    backUpBeforeUpgrade(db, backups);
  }
  db.execute('PRAGMA foreign_keys = ON');
  _migrate(db);
  return db;
}

void _migrate(Database db) {
  if (db.userVersion < 1) {
    db.execute('''
      BEGIN;
      CREATE TABLE categories (
        id   TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('expense', 'income'))
      ) STRICT;
      CREATE TABLE transactions (
        id          TEXT PRIMARY KEY,
        type        TEXT NOT NULL CHECK (type IN ('expense', 'income')),
        amount      INTEGER NOT NULL CHECK (amount > 0),
        currency    TEXT NOT NULL,
        category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
        date        TEXT NOT NULL CHECK (date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
        note        TEXT
      ) STRICT;
      CREATE INDEX transactions_date ON transactions(date);
      CREATE INDEX transactions_category ON transactions(category_id);
      PRAGMA user_version = 1;
      COMMIT;
    ''');
  }
  if (db.userVersion < 2) {
    // Names that are already duplicated get part of their id appended.
    // NOCASE only folds ASCII. CategoriesApi compares the full names.
    db.execute('''
      BEGIN;
      UPDATE categories SET name = name || ' (' || substr(id, 1, 8) || ')'
      WHERE EXISTS (
        SELECT 1 FROM categories other
        WHERE other.type = categories.type
          AND other.name = categories.name COLLATE NOCASE
          AND other.rowid < categories.rowid
      );
      CREATE UNIQUE INDEX categories_type_name
        ON categories(type, name COLLATE NOCASE);
      PRAGMA user_version = 2;
      COMMIT;
    ''');
  }
  if (db.userVersion < 3) {
    // Triggers count every write, including ones made without this server.
    db.execute('''
      BEGIN;
      CREATE TABLE sync_state (
        database_id TEXT NOT NULL,
        revision    INTEGER NOT NULL
      ) STRICT;
      INSERT INTO sync_state VALUES ('${const Uuid().v4()}', 1);
      ${[
      for (final table in ['categories', 'transactions'])
        for (final change in ['INSERT', 'UPDATE', 'DELETE']) '''
      CREATE TRIGGER ${table}_${change.toLowerCase()} AFTER $change ON $table
      BEGIN UPDATE sync_state SET revision = revision + 1; END;''',
    ].join()}
      PRAGMA user_version = 3;
      COMMIT;
    ''');
  }
}
