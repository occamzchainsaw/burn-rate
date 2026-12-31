import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'json.dart';
import 'middleware.dart';
import 'snapshot_api.dart';
import 'transactions_api.dart';
import 'categories_api.dart';
import '../db/sync_state.dart';
import '../repositories/transaction_repository.dart';
import '../repositories/category_repository.dart';

Handler buildHandler(
  TransactionRepository transactions,
  CategoryRepository categories, {
  required SyncState Function() readSyncState,
  required String apiKey,
  bool logging = true,
}) {
  final router = Router(
    notFoundHandler: (Request r) => jsonResponse({
      'error': 'No route for ${r.method} /${r.url}',
    }, status: 404),
  );

  router.get('/health', (Request _) => Response.ok('ok'));
  TransactionsApi(transactions, categories).register(router);
  CategoriesApi(categories, transactions).register(router);
  SnapshotApi(transactions, categories, readSyncState).register(router);

  var pipeline = const Pipeline();
  if (logging) pipeline = pipeline.addMiddleware(logRequests());
  return pipeline
      .addMiddleware(sendApiVersion())
      .addMiddleware(apiKeyAuth(apiKey))
      .addMiddleware(errorHandler())
      .addHandler(router.call);
}
