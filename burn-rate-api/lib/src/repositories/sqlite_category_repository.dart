import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../models/category.dart';
import 'category_repository.dart';

class SqliteCategoryRepository implements CategoryRepository {
  SqliteCategoryRepository(this._db);
  final Database _db;
  final _uuid = Uuid();

  @override
  Future<List<Category>> list({TransactionType? type}) async {
    final rows = type == null
        ? _db.select('SELECT * FROM categories ORDER BY name COLLATE NOCASE')
        : _db.select(
            'SELECT * FROM categories WHERE type = ? ORDER BY name COLLATE NOCASE',
            [type.name],
          );
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  Future<Category?> getById(String id) async {
    final rows = _db.select('SELECT * FROM categories WHERE id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<Category> create(CategoryInput input, {String? id}) async {
    final category = Category.fromInput(id ?? _uuid.v4(), input);
    _db.execute('INSERT INTO categories (id, name, type) VALUES (?, ?, ?)', [
      category.id,
      category.name,
      category.type.name,
    ]);
    return category;
  }

  @override
  Future<Category?> replace(String id, CategoryInput input) async {
    _db.execute('UPDATE categories SET name = ?, type = ? WHERE id = ?', [
      input.name,
      input.type.name,
      id,
    ]);
    return _db.updatedRows == 0 ? null : Category.fromInput(id, input);
  }

  @override
  Future<bool> delete(String id) async {
    _db.execute('DELETE FROM categories WHERE id = ?', [id]);
    return _db.updatedRows > 0;
  }

  Category _fromRow(Row row) => Category.fromInput(
    row['id'] as String,
    CategoryInput(
      name: row['name'] as String,
      type: TransactionType.parse(row['type']),
    ),
  );
}
