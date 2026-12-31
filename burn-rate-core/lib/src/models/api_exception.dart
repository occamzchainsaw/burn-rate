class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// The server can't do something that this app needs.
class ServerTooOldException implements Exception {
  const ServerTooOldException();

  @override
  String toString() => 'ServerTooOldException';
}

class ApiConnectionException implements Exception {
  const ApiConnectionException(this.message);
  final String message;

  @override
  String toString() => 'ApiConnectionException: $message';
}
