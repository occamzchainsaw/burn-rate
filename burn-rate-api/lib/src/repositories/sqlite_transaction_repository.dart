import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../models/transaction.dart';
import 'transaction_repository.dart';

class SqliteTransactionRepository implements TransactionRepository {
  SqliteTransactionRepository(this._db);
  final Database _db;
  final _uuid = Uuid();

  @override
  Future<List<Transaction>> list({
    DateTime? from,
    DateTime? to,
    TransactionType? type,
    String? categoryId,
  }) async {
    final where = <String>[];
    final params = <Object?>[];

    if (from != null) {
      where.add('date >= ?');
      params.add(formatDate(from));
    }
    if (to != null) {
      where.add('date <= ?');
      params.add(formatDate(to));
    }
    if (type != null) {
      where.add('type = ?');
      params.add(type.name);
    }
    if (categoryId != null) {
      where.add('category_id = ?');
      params.add(categoryId);
    }

    final sql =
        'SELECT * FROM transactions'
        '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'}'
        ' ORDER BY date';
    return [for (final row in _db.select(sql, params)) _fromRow(row)];
  }

  @override
  Future<Transaction?> getById(String id) async {
    final rows = _db.select('SELECT * FROM transactions WHERE id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<Transaction> create(TransactionInput input, {String? id}) async {
    final transaction = Transaction.fromInput(id ?? _uuid.v4(), input);
    _db.execute(
      'INSERT INTO transactions (id, type, amount, currency, category_id, date, note) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        transaction.id,
        transaction.type.name,
        transaction.amount,
        transaction.currency,
        transaction.categoryId,
        formatDate(input.date),
        transaction.note,
      ],
    );
    return transaction;
  }

  @override
  Future<Transaction?> replace(String id, TransactionInput input) async {
    _db.execute(
      'UPDATE transactions SET type = ?, amount = ?, currency = ?, category_id = ?, date = ?, note = ? WHERE id = ?',
      [
        input.type.name,
        input.amount,
        input.currency,
        input.categoryId,
        formatDate(input.date),
        input.note,
        id,
      ],
    );
    return _db.updatedRows == 0 ? null : Transaction.fromInput(id, input);
  }

  @override
  Future<bool> delete(String id) async {
    _db.execute('DELETE FROM transactions WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  @override
  Future<bool> existsWithCategory(String categoryId) async {
    final rows = _db.select(
      'SELECT EXISTS(SELECT 1 FROM transactions WHERE category_id = ?) AS found',
      [categoryId],
    );
    return rows.single['found'] == 1;
  }

  Transaction _fromRow(Row row) => Transaction.fromInput(
    row['id'] as String,
    TransactionInput(
      type: TransactionType.parse(row['type']),
      amount: row['amount'] as int,
      currency: row['currency'] as String,
      categoryId: row['category_id'] as String,
      date: parseDate(row['date']),
      note: row['note'] as String?,
    ),
  );
}
