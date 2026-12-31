import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../models/category.dart';
import '../models/snapshot.dart';
import '../models/transaction.dart';

/// A change that the store doesn't accept.
class StoreException implements Exception {
  const StoreException(this.message);

  final String message;

  @override
  String toString() => 'StoreException: $message';
}

enum ItemKind { category, transaction }

/// Something that was saved or deleted here and not sent to the server yet.
class PendingChange {
  const PendingChange(this.number, this.kind, this.id);

  /// Every change gets a new one, also if the item was pending already
  final int number;
  final ItemKind kind;
  final String id;
}

/// This device's own copy of all data, in a SQLite file.
///
/// Several stores may have the same file open, for example the app and the
/// quick-add pop-up.
class LocalStore {
  LocalStore(this._db) {
    _db.execute('PRAGMA busy_timeout = 5000');
    _db.execute('PRAGMA journal_mode = WAL');
    _migrate();
  }

  LocalStore.open(String path) : this(sqlite3.open(path));

  final Database _db;
  static const _uuid = Uuid();

  void close() => _db.close();

  /// Sorted by name
  List<Category> categories() =>
      [for (final row in _db.select('SELECT * FROM categories')) _category(row)]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Category? categoryById(String id) {
    final rows = _db.select('SELECT * FROM categories WHERE id = ?', [id]);
    return rows.isEmpty ? null : _category(rows.single);
  }

  /// From [from] up to and including [to], newest first. Empty [categoryIds]
  /// stand for all categories.
  List<Transaction> transactions({
    DateTime? from,
    DateTime? to,
    Set<String> categoryIds = const {},
  }) => [
    for (final row in _db.select(
      'SELECT * FROM transactions '
      'WHERE date BETWEEN ? AND ? AND ${_isIn(categoryIds)} '
      'ORDER BY date DESC, rowid DESC',
      [
        from == null ? '0000' : formatDate(from),
        to == null ? '9999-12-31' : formatDate(to),
        ...categoryIds,
      ],
    ))
      _transaction(row),
  ];

  /// The first day of every month that has transactions, newest first. Empty
  /// [categoryIds] stand for all categories.
  List<DateTime> months({Set<String> categoryIds = const {}}) => [
    for (final row in _db.select(
      'SELECT DISTINCT substr(date, 1, 7) AS month FROM transactions '
      'WHERE ${_isIn(categoryIds)} ORDER BY month DESC',
      [...categoryIds],
    ))
      parseDate('${row['month']}-01'),
  ];

  static String _isIn(Set<String> categoryIds) => categoryIds.isEmpty
      ? 'TRUE'
      : 'category_id IN (${List.filled(categoryIds.length, '?').join(', ')})';

  Transaction? transactionById(String id) {
    final rows = _db.select('SELECT * FROM transactions WHERE id = ?', [id]);
    return rows.isEmpty ? null : _transaction(rows.single);
  }

  /// Number of transactions by category id
  Map<String, int> transactionCounts() => {
    for (final row in _db.select(
      'SELECT category_id, COUNT(*) AS n FROM transactions GROUP BY category_id',
    ))
      row['category_id'] as String: row['n'] as int,
  };

  /// Creates a category, or replaces the one with [id].
  Category saveCategory(CategoryDraft draft, {String? id}) => _write(() {
    final name = draft.name.toLowerCase();
    for (final other in categories()) {
      if (other.id != id &&
          other.type == draft.type &&
          other.name.toLowerCase() == name) {
        throw StoreException(
          "An ${draft.type.name} category named '${other.name}' already exists",
        );
      }
    }
    final category = Category(
      id: id ?? _uuid.v4(),
      name: draft.name,
      type: draft.type,
    );
    _putCategory(category);
    _addPending(ItemKind.category, category.id);
    return category;
  });

  void deleteCategory(String id) => _write(() {
    final uses = _db.select(
      'SELECT EXISTS(SELECT 1 FROM transactions WHERE category_id = ?) AS found',
      [id],
    );
    if (uses.single['found'] == 1) {
      throw StoreException(
        "'${categoryById(id)?.name}' still has transactions",
      );
    }
    _db.execute('DELETE FROM categories WHERE id = ?', [id]);
    _addPending(ItemKind.category, id);
  });

  /// Creates a transaction, or replaces the one with [id].
  Transaction saveTransaction(TransactionDraft draft, {String? id}) =>
      _write(() {
        final transaction = Transaction(
          id: id ?? _uuid.v4(),
          type: draft.type,
          amount: draft.amount,
          currency: draft.currency,
          categoryId: draft.categoryId,
          date: draft.date,
          note: draft.note,
        );
        _putTransaction(transaction);
        _addPending(ItemKind.transaction, transaction.id);
        return transaction;
      });

  void deleteTransaction(String id) => _write(() {
    _db.execute('DELETE FROM transactions WHERE id = ?', [id]);
    _addPending(ItemKind.transaction, id);
  });

  /// Oldest first
  List<PendingChange> pendingChanges() => [
    for (final row in _db.select('SELECT * FROM pending ORDER BY number'))
      PendingChange(
        row['number'] as int,
        ItemKind.values.byName(row['kind'] as String),
        row['id'] as String,
      ),
  ];

  /// False once it was sent, or when the item has changed again since.
  bool isPending(PendingChange change) => _db.select(
    'SELECT 1 FROM pending WHERE number = ?',
    [change.number],
  ).isNotEmpty;

  /// The version of the server's data that this copy was last made from, or
  /// null if it has to be fetched again.
  DatabaseVersion? get version {
    final row = _syncState;
    final revision = row['revision'] as int?;
    return revision == null
        ? null
        : DatabaseVersion(row['database_id'] as String, revision);
  }

  /// The server database this copy belongs to, or null before the first sync
  String? get databaseId => _syncState['database_id'] as String?;

  /// UTC, or null before the first sync
  DateTime? get syncedAt => switch (_syncState['synced_at'] as int?) {
    null => null,
    final ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
  };

  /// What the server didn't accept, until the user has read it
  String? get problem => _syncState['problem'] as String?;
  set problem(String? text) =>
      _db.execute('UPDATE sync_state SET problem = ?', [text]);

  void markSynced(DateTime time) => _db.execute(
    'UPDATE sync_state SET synced_at = ?',
    [time.millisecondsSinceEpoch],
  );

  /// Forgets a sent change, unless the item has changed again since.
  void markSent(PendingChange change) =>
      _db.execute('DELETE FROM pending WHERE number = ?', [change.number]);

  /// Gives up a change. The next sync brings back what the server has.
  void dropChange(PendingChange change) => _write(() {
    markSent(change);
    _db.execute('UPDATE sync_state SET revision = NULL');
  });

  /// Sends a category to the server again, which has deleted it.
  void resendCategory(String id) =>
      _write(() => _addPending(ItemKind.category, id));

  /// Replaces a category that only exists here with one from the server.
  void mergeCategory(String id, {required Category into}) => _write(() {
    _putCategory(into);
    final moved = _db.select(
      'SELECT id FROM transactions WHERE category_id = ?',
      [id],
    );
    _db.execute(
      'UPDATE transactions SET category_id = ? WHERE category_id = ?',
      [into.id, id],
    );
    for (final row in moved) {
      _addPending(ItemKind.transaction, row['id'] as String);
    }
    _db.execute('DELETE FROM categories WHERE id = ?', [id]);
    _db.execute('DELETE FROM pending WHERE id = ?', [id]);
  });

  /// Takes over everything from the server except items with pending changes.
  void apply(Snapshot snapshot) => _write(() {
    // Another store on this file may have applied a newer one meanwhile.
    final current = version;
    if (current != null &&
        current.databaseId == snapshot.version.databaseId &&
        current.revision > snapshot.version.revision) {
      return;
    }

    final pending = {for (final change in pendingChanges()) change.id};
    final transactionIds = {for (final t in snapshot.transactions) t.id};
    for (final id in _ids('transactions')) {
      if (!transactionIds.contains(id) && !pending.contains(id)) {
        _db.execute('DELETE FROM transactions WHERE id = ?', [id]);
      }
    }
    for (final t in snapshot.transactions) {
      if (!pending.contains(t.id)) _putTransaction(t);
    }

    // A pending transaction can still need a category the server has deleted.
    final needed = {
      for (final c in snapshot.categories) c.id,
      ...transactionCounts().keys,
    };
    for (final id in _ids('categories')) {
      if (!needed.contains(id) && !pending.contains(id)) {
        _db.execute('DELETE FROM categories WHERE id = ?', [id]);
      }
    }
    for (final c in snapshot.categories) {
      if (!pending.contains(c.id)) _putCategory(c);
    }

    _db.execute('UPDATE sync_state SET database_id = ?, revision = ?', [
      snapshot.version.databaseId,
      snapshot.version.revision,
    ]);
  });

  /// Empties the store, so the next sync fills it from the server.
  void clear() => _write(() {
    _db.execute('DELETE FROM pending');
    _db.execute('DELETE FROM transactions');
    _db.execute('DELETE FROM categories');
    _forgetServer();
  });

  /// Marks everything as pending, so the next sync uploads it.
  void uploadEverything() => _write(() {
    for (final id in _ids('categories')) {
      _addPending(ItemKind.category, id);
    }
    for (final id in _ids('transactions')) {
      _addPending(ItemKind.transaction, id);
    }
    _forgetServer();
  });

  void _forgetServer() => _db.execute(
    'UPDATE sync_state '
    'SET database_id = NULL, revision = NULL, synced_at = NULL, problem = NULL',
  );

  Row get _syncState => _db.select('SELECT * FROM sync_state').single;

  List<String> _ids(String table) => [
    for (final row in _db.select('SELECT id FROM $table')) row['id'] as String,
  ];

  void _putCategory(Category c) => _db.execute(
    'INSERT INTO categories (id, name, type) VALUES (?, ?, ?) '
    'ON CONFLICT (id) DO UPDATE SET name = excluded.name, type = excluded.type',
    [c.id, c.name, c.type.name],
  );

  void _putTransaction(Transaction t) => _db.execute(
    'INSERT INTO transactions '
    '(id, type, amount, currency, category_id, date, note) '
    'VALUES (?, ?, ?, ?, ?, ?, ?) '
    'ON CONFLICT (id) DO UPDATE SET type = excluded.type, '
    'amount = excluded.amount, currency = excluded.currency, '
    'category_id = excluded.category_id, date = excluded.date, '
    'note = excluded.note',
    [
      t.id,
      t.type.name,
      t.amount,
      t.currency,
      t.categoryId,
      formatDate(t.date),
      t.note,
    ],
  );

  void _addPending(ItemKind kind, String id) => _db.execute(
    'INSERT OR REPLACE INTO pending (kind, id) VALUES (?, ?)',
    [kind.name, id],
  );

  /// Runs [action] completely or not at all.
  T _write<T>(T Function() action) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _migrate() => _write(() {
    if (_db.userVersion < 1) {
      _db.execute('''
        CREATE TABLE categories (
          id   TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          type TEXT NOT NULL
        ) STRICT;
        CREATE TABLE transactions (
          id          TEXT PRIMARY KEY,
          type        TEXT NOT NULL,
          amount      INTEGER NOT NULL,
          currency    TEXT NOT NULL,
          category_id TEXT NOT NULL,
          date        TEXT NOT NULL,
          note        TEXT
        ) STRICT;
        CREATE INDEX transactions_date ON transactions(date);
        CREATE INDEX transactions_category ON transactions(category_id);
        CREATE TABLE pending (
          number INTEGER PRIMARY KEY AUTOINCREMENT,
          kind   TEXT NOT NULL,
          id     TEXT NOT NULL UNIQUE
        ) STRICT;
        CREATE TABLE sync_state (
          database_id TEXT,
          revision    INTEGER,
          synced_at   INTEGER,
          problem     TEXT
        ) STRICT;
        INSERT INTO sync_state DEFAULT VALUES;
        PRAGMA user_version = 1;
      ''');
    }
  });

  static Category _category(Row row) => Category(
    id: row['id'] as String,
    name: row['name'] as String,
    type: TransactionType.parse(row['type']),
  );

  static Transaction _transaction(Row row) => Transaction(
    id: row['id'] as String,
    type: TransactionType.parse(row['type']),
    amount: row['amount'] as int,
    currency: row['currency'] as String,
    categoryId: row['category_id'] as String,
    date: parseDate(row['date']),
    note: row['note'] as String?,
  );
}
