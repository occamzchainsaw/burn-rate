import 'package:http/http.dart' as http;

import '../models/snapshot.dart';
import 'api_http.dart';
import 'categories_client.dart';
import 'transactions_client.dart';

class BurnRateClient {
  BurnRateClient(
    Uri baseUrl, {
    http.Client? httpClient,
    String apiKey = '',
    Duration timeout = const Duration(seconds: 10),
  }) : _http = ApiHttp(
         baseUrl,
         httpClient: httpClient,
         apiKey: apiKey,
         timeout: timeout,
       ) {
    categories = CategoriesClient(_http);
    transactions = TransactionsClient(_http);
  }

  final ApiHttp _http;
  late final CategoriesClient categories;
  late final TransactionsClient transactions;

  /// Everything the server has, or null if that is still [known].
  Future<Snapshot?> snapshot({DatabaseVersion? known}) async {
    final json = await _http.send(
      'GET',
      '/api/v1/snapshot',
      headers: {if (known != null) 'if-none-match': '"$known"'},
    );
    return json == null
        ? null
        : Snapshot.fromJson(json as Map<String, dynamic>);
  }

  void close() => _http.close();
}
