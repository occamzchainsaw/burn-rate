import 'dart:convert';
import 'dart:io';

import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:shelf/shelf.dart';

import '../errors.dart';
import 'json.dart';

Middleware sendApiVersion() => createMiddleware(
  responseHandler: (response) =>
      response.change(headers: {apiVersionHeader: '$apiVersion'}),
);

Middleware errorHandler() {
  return (Handler inner) {
    return (Request request) async {
      try {
        return await inner(request);
      } on ApiException catch (e) {
        return jsonResponse({'error': e.message}, status: e.statusCode);
      } catch (e, stack) {
        stderr.writeln(
          'Unhandled error on ${request.method} ${request.requestedUri}\n$e\n$stack',
        );
        return jsonResponse({'error': 'Internal Server Error'}, status: 500);
      }
    };
  };
}

Middleware apiKeyAuth(String expectedKey) {
  final expected = utf8.encode(expectedKey);
  return (Handler inner) => (Request request) {
    if (request.url.path == 'health') return inner(request);

    final header = request.headers['authorization'];
    const prefix = 'Bearer ';
    if (header == null ||
        !header.startsWith(prefix) ||
        !_constantTimeEquals(
          utf8.encode(header.substring(prefix.length)),
          expected,
        )) {
      return jsonResponse({'error': 'Unauthorised'}, status: 401);
    }
    return inner(request);
  };
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
