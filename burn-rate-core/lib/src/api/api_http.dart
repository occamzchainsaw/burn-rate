import 'dart:async';
import 'dart:convert';

import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:http/http.dart' as http;

import '../models/api_exception.dart';

class ApiHttp {
  ApiHttp(
    this._baseUrl, {
    required this.apiKey,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  }) : _http = httpClient ?? http.Client();

  final Uri _baseUrl;
  final String apiKey;
  final http.Client _http;
  final Duration timeout;

  void close() => _http.close();

  /// The decoded JSON body, or null if there is none.
  Future<Object?> send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    final Uri url = _baseUrl.replace(
      path: path,
      queryParameters: query.isEmpty ? null : query,
    );

    final request = http.Request(method, url)..headers.addAll(headers);
    if (apiKey.isNotEmpty) {
      request.headers['authorization'] = 'Bearer $apiKey';
    }
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw ApiConnectionException('No response within ${timeout.inSeconds} s');
    } on Exception catch (e) {
      throw ApiConnectionException('Request failed: $e');
    }

    // For example, Tailscale answers by itself while the server is down.
    final serverVersion = int.tryParse(
      response.headers[apiVersionHeader] ?? '',
    );
    if (serverVersion == null) {
      throw ApiConnectionException(
        'HTTP ${response.statusCode}, but not from a Burn Rate server',
      );
    }
    if (serverVersion < apiVersion) throw const ServerTooOldException();

    final isOk = response.statusCode >= 200 && response.statusCode <= 299;
    if (!isOk && response.statusCode != 304) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }

    if (response.body.isEmpty) return null;
    return jsonDecode(response.body);
  }

  String _errorMessage(http.Response response) {
    final fallback = response.reasonPhrase ?? 'HTTP ${response.statusCode}';
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> && decoded['error'] is String
          ? decoded['error'] as String
          : fallback;
    } on FormatException {
      return fallback;
    }
  }
}
