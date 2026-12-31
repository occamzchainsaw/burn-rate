import 'dart:async';
import 'dart:convert';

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

  Future<Object?> send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Object? body,
  }) async {
    final Uri url = _baseUrl.replace(
      path: path,
      queryParameters: query.isEmpty ? null : query,
    );

    final request = http.Request(method, url);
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

    if (response.statusCode < 200 || response.statusCode > 299) {
      throw ApiException(response.statusCode, _errorMessage(response));
    }

    if (response.body.isEmpty) return null;
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const ApiConnectionException(
        'The response is not JSON. Is this the Burn Rate server?',
      );
    }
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
