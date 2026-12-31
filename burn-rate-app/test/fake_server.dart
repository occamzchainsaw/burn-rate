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

/// The real API with in-memory storage, called without a network.
class FakeServer {
  final _handler = api.buildHandler(
    api.InMemoryTransactionRepository(),
    api.InMemoryCategoryRepository(),
    apiKey: testApiKey,
    logging: false,
  );

  bool isReachable = true;

  BurnRateClient connect(Connection connection) => BurnRateClient(
    connection.url,
    apiKey: connection.apiKey,
    httpClient: MockClient((request) async {
      if (!isReachable) throw http.ClientException('Connection refused');
      final response = await _handler(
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
