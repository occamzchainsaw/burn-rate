import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;

/// All categories, and the transactions of one month, as the server has them.
/// Every change goes to the server first and is then loaded back.
class Ledger extends ChangeNotifier {
  Ledger(this._client, {required DateTime month}) : _month = _firstDay(month);

  final BurnRateClient _client;

  DateTime get month => _month;
  DateTime _month;

  /// Sorted by name
  List<Category> get categories => _categories;
  List<Category> _categories = const [];

  /// Newest first
  List<Transaction> get transactions => _transactions;
  List<Transaction> _transactions = const [];

  bool get isLoading => _isLoading;
  bool _isLoading = false;

  /// Why the last load failed
  Object? get error => _error;
  Object? _error;

  int _loadId = 0;

  Category? categoryById(String id) {
    for (final category in _categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  Future<void> showMonth(DateTime month) {
    final first = _firstDay(month);
    if (first != _month) {
      _month = first;
      _transactions = const [];
    }
    return load();
  }

  Future<void> load() async {
    // Only the newest load may write its result.
    final id = ++_loadId;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final categories = _client.categories.list();
      final transactions = _client.transactions.list(
        from: _month,
        to: DateTime.utc(_month.year, _month.month + 1, 0),
      );
      await Future.wait([categories, transactions]);
      if (id != _loadId) return;
      _categories = await categories;
      _transactions = (await transactions).reversed.toList();
    } on Exception catch (e) {
      if (id != _loadId) return;
      _error = e;
    }
    _isLoading = false;
    notifyListeners();
  }

  /// Creates a transaction, or replaces the one with [id]. Then shows the
  /// month it belongs to.
  Future<void> saveTransaction(TransactionDraft draft, {String? id}) async {
    if (id == null) {
      await _client.transactions.create(draft);
    } else {
      await _client.transactions.replace(id, draft);
    }
    await showMonth(draft.date);
  }

  Future<void> deleteTransaction(String id) async {
    await _client.transactions.delete(id);
    await load();
  }

  /// Creates a category, or replaces the one with [id].
  Future<Category> saveCategory(CategoryDraft draft, {String? id}) async {
    final saved = id == null
        ? await _client.categories.create(draft)
        : await _client.categories.replace(id, draft);
    await load();
    return saved;
  }

  Future<void> deleteCategory(String id) async {
    await _client.categories.delete(id);
    await load();
  }

  @override
  void dispose() {
    _loadId++;
    super.dispose();
  }

  static DateTime _firstDay(DateTime date) =>
      DateTime.utc(date.year, date.month);
}
