import 'package:burn_rate_api/burn_rate_api.dart' as api;
import 'package:burn_rate_app/src/connection.dart';
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart' as shelf;

const testApiKey = 'test-api-key-0123456789012345678';

final testConnection = Connection(
  url: Uri.parse('https://server.test'),
  apiKey: testApiKey,
);

/// The real API on an in-memory database, called without a network.
class FakeServer {
  var _db = api.openDatabase(':memory:');

  bool isReachable = true;

  /// Requests wait for this before they are answered.
  Future<void>? hold;

  /// What happens when the server is set up again without a backup.
  void loseEverything() => _db = api.openDatabase(':memory:');

  BurnRateClient connect(Connection connection) => BurnRateClient(
    connection.url,
    apiKey: connection.apiKey,
    httpClient: MockClient((request) async {
      await hold;
      if (!isReachable) throw http.ClientException('Connection refused');
      final handler = api.buildHandler(
        api.SqliteTransactionRepository(_db),
        api.SqliteCategoryRepository(_db),
        readSyncState: () => api.readSyncState(_db),
        apiKey: testApiKey,
        logging: false,
      );
      final response = await handler(
        shelf.Request(
          request.method,
          request.url,
          headers: request.headers,
          body: request.body,
        ),
      );
      return http.Response(
        await response.readAsString(),
        response.statusCode,
        headers: response.headers,
      );
    }),
  );
}
