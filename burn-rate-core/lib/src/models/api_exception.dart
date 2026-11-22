class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiConnectionException implements Exception {
  const ApiConnectionException(this.message);
  final String message;

  @override
  String toString() => 'ApiConnectionException: $message';
}
