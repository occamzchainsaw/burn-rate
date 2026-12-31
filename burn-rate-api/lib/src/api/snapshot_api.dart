import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../db/sync_state.dart';
import '../repositories/category_repository.dart';
import '../repositories/transaction_repository.dart';
import 'json.dart';

/// Everything at once, for clients that keep their own copy.
class SnapshotApi {
  SnapshotApi(this._transactions, this._categories, this._readSyncState);

  final TransactionRepository _transactions;
  final CategoryRepository _categories;
  final SyncState Function() _readSyncState;

  void register(Router router) => router.get('/api/v1/snapshot', _get);

  Future<Response> _get(Request request) async {
    // Read before the data: a write in between makes the revision too old, so
    // the client asks again. Too new would hide that write from it.
    final state = _readSyncState();
    final etag = '"${state.databaseId}.${state.revision}"';
    if (request.headers['if-none-match'] == etag) {
      return Response.notModified(headers: {'etag': etag});
    }
    return jsonResponse(
      {
        'databaseId': state.databaseId,
        'revision': state.revision,
        'categories': await _categories.list(),
        'transactions': await _transactions.list(),
      },
      headers: {'etag': etag},
    );
  }
}
