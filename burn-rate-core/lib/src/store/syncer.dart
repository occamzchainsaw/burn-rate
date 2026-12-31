import '../api/burn_rate_client.dart';
import '../models/api_exception.dart';
import 'local_store.dart';

/// The server has another database than at the last sync, or an older state
/// of it, such as a restored backup. Syncing would delete data on one side, so
/// the user has to choose: [LocalStore.clear] or [LocalStore.uploadEverything].
class OtherDatabaseException implements Exception {
  const OtherDatabaseException();

  @override
  String toString() => 'OtherDatabaseException';
}

/// Brings a [LocalStore] and the server to the same state. When an item was
/// changed on two devices, the last one to sync wins.
class Syncer {
  Syncer(this._client, this._store);

  final BurnRateClient _client;
  final LocalStore _store;

  /// Enough for a chain of changes that wait for each other. Whatever is left
  /// then is tried again at the next sync.
  static const _maxRounds = 5;

  /// Throws an [ApiException], [ApiConnectionException],
  /// [ServerTooOldException] or [OtherDatabaseException]. Changes that weren't
  /// sent stay pending.
  Future<void> sync() async {
    await _pull();
    if (_store.pendingChanges().isNotEmpty) {
      _store.problem = await _push() ?? _store.problem;
      await _pull();
    }
    _store.markSynced(DateTime.now());
  }

  Future<void> _pull() async {
    final databaseId = _store.databaseId;
    final known = _store.version;
    final snapshot = await _client.snapshot(known: known);
    if (snapshot == null) return;
    if (databaseId != null && snapshot.version.databaseId != databaseId ||
        known != null && snapshot.version.revision < known.revision) {
      throw const OtherDatabaseException();
    }
    _store.apply(snapshot);
  }

  /// Returns why the server refused a change, or null if it took them all.
  Future<String?> _push() async {
    String? problem;
    for (var round = 0; round < _maxRounds; round++) {
      // A refused change can be in the way of another one, for example a
      // category name that is only free after the next change. So keep sending
      // while that helps.
      var refused = <PendingChange, ApiException>{};
      var queue = _store.pendingChanges();
      while (queue.isNotEmpty) {
        refused = {};
        for (final change in queue) {
          try {
            await _send(change);
            _store.markSent(change);
          } on ApiException catch (e) {
            if (!_isRefusal(e)) rethrow;
            refused[change] = e;
          }
        }
        if (refused.length == queue.length) break;
        queue = [...refused.keys];
      }
      if (refused.isEmpty) break;

      var canRetry = false;
      for (final MapEntry(key: change, value: error) in refused.entries) {
        final message = await _resolve(change, error);
        if (message == null) canRetry = true;
        problem = message ?? problem;
      }
      if (!canRetry) break;
    }
    return problem;
  }

  Future<void> _send(PendingChange change) async {
    switch (change.kind) {
      case ItemKind.category:
        final category = _store.categoryById(change.id);
        await (category == null
            ? _ignoreMissing(_client.categories.delete(change.id))
            : _client.categories.put(category.id, category.draft));
      case ItemKind.transaction:
        final transaction = _store.transactionById(change.id);
        await (transaction == null
            ? _ignoreMissing(_client.transactions.delete(change.id))
            : _client.transactions.put(transaction.id, transaction.draft));
    }
  }

  Future<void> _ignoreMissing(Future<void> deletion) async {
    try {
      await deletion;
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }
  }

  /// The request itself is the reason, so repeating it won't help.
  static bool _isRefusal(ApiException e) =>
      const {400, 404, 409}.contains(e.statusCode);

  /// Deals with a refusal so that the next round can succeed, or returns what
  /// to tell the user.
  Future<String?> _resolve(PendingChange change, ApiException error) async {
    // Changed since, for example by merging its category.
    if (!_store.isPending(change)) return null;

    if (change.kind == ItemKind.transaction) {
      // Another device deleted the category while this one still used it.
      final id = _store.transactionById(change.id)?.categoryId;
      if (id != null && _store.categoryById(id) != null) {
        final onServer = await _client.categories.list();
        if (!onServer.any((c) => c.id == id)) {
          _store.resendCategory(id);
          return null;
        }
      }
      return error.message;
    }

    final category = _store.categoryById(change.id);
    if (category == null) {
      // Deleted here, but another device uses it.
      _store.dropChange(change);
      return error.message;
    }
    final onServer = await _client.categories.list();
    final name = category.name.toLowerCase();
    for (final other in onServer) {
      if (other.type != category.type || other.name.toLowerCase() != name) {
        continue;
      }
      if (onServer.any((c) => c.id == category.id)) {
        // Renamed here to a name that another device has used meanwhile.
        _store.dropChange(change);
        return error.message;
      }
      // Both devices added it. Keep one.
      _store.mergeCategory(category.id, into: other);
      return null;
    }
    return error.message;
  }
}
