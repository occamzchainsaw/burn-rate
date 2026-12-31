import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'device.dart';

/// All categories, and the transactions of a month or of what the user has
/// filtered, as this device has them.
/// Changes are stored here first and then synced with the server.
class Ledger extends ChangeNotifier {
  Ledger(this._store, {required DateTime month, this._client})
    : _from = _firstDay(month),
      _to = _lastDay(month) {
    _read();
  }

  final LocalStore _store;

  /// Null until the user has entered a server
  BurnRateClient? _client;

  /// The first day that is shown
  DateTime get from => _from;
  DateTime _from;

  /// The last day that is shown
  DateTime get to => _to;
  DateTime _to;

  /// Whether exactly one month is shown
  bool get isMonth => _from == _firstDay(_from) && _to == _lastDay(_from);

  /// Ids of the shown categories. Empty stands for all.
  Set<String> get categoryIds => _categoryIds;
  Set<String> _categoryIds = const {};

  bool get isFiltered => !isMonth || _categoryIds.isNotEmpty;

  /// The next month to go back to. Months without any of the shown categories
  /// are left out, except the current one.
  DateTime? get previousMonth => _previousMonth;
  DateTime? _previousMonth;

  /// Like [previousMonth], in the other direction
  DateTime? get nextMonth => _nextMonth;
  DateTime? _nextMonth;

  /// Sorted by name
  List<Category> get categories => _categories;
  late List<Category> _categories;

  /// Newest first
  List<Transaction> get transactions => _transactions;
  late List<Transaction> _transactions;

  /// Ids of everything that waits to be sent to the server
  Set<String> get pendingIds => _pendingIds;
  late Set<String> _pendingIds;

  /// UTC, or null before the first sync
  DateTime? get syncedAt => _store.syncedAt;

  /// Something the server didn't accept
  String? get problem => _store.problem;

  bool get isSyncing => _running != null;
  Future<void>? _running;
  bool _syncAgain = false;

  /// Why the last sync failed
  Object? get syncError => _syncError;
  Object? _syncError;

  bool _isDisposed = false;

  Category? categoryById(String id) {
    for (final category in _categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  /// The categories of [type], most used first
  List<Category> categoriesByUse(TransactionType type) {
    final counts = _store.transactionCounts();
    return [
      for (final category in _categories)
        if (category.type == type) category,
    ]..sort((a, b) {
      final byUse = (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0);
      return byUse != 0
          ? byUse
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  /// The dates that can be filtered: all months from the oldest to the newest
  /// transaction, the current month and what is shown.
  ({DateTime first, DateTime last}) get allDates {
    final months = [..._store.months(), today(), _from, _to]..sort();
    return (first: _firstDay(months.first), last: _lastDay(months.last));
  }

  /// Shows the month that [day] is in.
  void showMonth(DateTime day) => filter(
    from: _firstDay(day),
    to: _lastDay(day),
    categoryIds: _categoryIds,
  );

  void filter({
    required DateTime from,
    required DateTime to,
    required Set<String> categoryIds,
  }) {
    _from = from;
    _to = to;
    _categoryIds = categoryIds;
    reload();
  }

  /// Shows all categories, and a whole month again.
  void clearFilter() {
    _categoryIds = const {};
    showMonth(_to);
  }

  /// Reads the store again, which others may have changed.
  void reload() {
    if (_isDisposed) return;
    _read();
    notifyListeners();
  }

  void _read() {
    _categories = _store.categories();
    // Another device may have deleted some of them.
    _categoryIds = {
      for (final category in _categories)
        if (_categoryIds.contains(category.id)) category.id,
    };
    _transactions = _store.transactions(
      from: _from,
      to: _to,
      categoryIds: _categoryIds,
    );
    final months = [
      ..._store.months(categoryIds: _categoryIds),
      _firstDay(today()),
    ]..sort();
    _previousMonth = months.where((m) => m.isBefore(_from)).lastOrNull;
    _nextMonth = months.where((m) => m.isAfter(_to)).firstOrNull;
    _pendingIds = {for (final change in _store.pendingChanges()) change.id};
  }

  /// Creates a transaction, or replaces the one with [id]. If the filter or
  /// another month would hide it, shows its month without the filter.
  void saveTransaction(TransactionDraft draft, {String? id}) {
    _store.saveTransaction(draft, id: id);
    if (_categoryIds.isNotEmpty && !_categoryIds.contains(draft.categoryId)) {
      _categoryIds = const {};
    }
    if (draft.date.isBefore(_from) || draft.date.isAfter(_to)) {
      showMonth(draft.date);
    } else {
      reload();
    }
    sync();
  }

  void deleteTransaction(String id) {
    _store.deleteTransaction(id);
    reload();
    sync();
  }

  /// Creates a category, or replaces the one with [id].
  Category saveCategory(CategoryDraft draft, {String? id}) {
    final saved = _store.saveCategory(draft, id: id);
    reload();
    sync();
    return saved;
  }

  void deleteCategory(String id) {
    _store.deleteCategory(id);
    reload();
    sync();
  }

  void dismissProblem() {
    _store.problem = null;
    reload();
  }

  /// Syncs with another server from now on.
  Future<void> connect(BurnRateClient client) {
    _client = client;
    return sync();
  }

  /// Replaces everything on this device with what the server has.
  Future<void> useServerData() {
    _store.clear();
    reload();
    return sync();
  }

  /// Sends everything on this device to the server.
  Future<void> uploadEverything() {
    _store.uploadEverything();
    reload();
    return sync();
  }

  /// Never throws: a failure is in [syncError]. A sync that is asked for while
  /// another one runs follows it.
  Future<void> sync() {
    _syncAgain = true;
    return _running ??= _syncUntilDone();
  }

  Future<void> _syncUntilDone() async {
    // Lets the caller see isSyncing before anything else happens.
    await null;
    while (_syncAgain && !_isDisposed) {
      _syncAgain = false;
      final client = _client;
      if (client == null) break;
      notifyListeners();
      try {
        await Syncer(client, _store).sync();
        _syncError = null;
      } on Exception catch (e) {
        _syncError = e;
      }
      reload();
    }
    _running = null;
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  static DateTime _firstDay(DateTime date) =>
      DateTime.utc(date.year, date.month);

  static DateTime _lastDay(DateTime date) =>
      DateTime.utc(date.year, date.month + 1, 0);
}
