import 'package:sqlite3/sqlite3.dart';

Database openDatabase(String path) {
  final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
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
}
