import 'package:burn_rate_core/burn_rate_core.dart';

String describeError(Object error) => switch (error) {
  ApiException(statusCode: 401) => 'The server rejected the API key.',
  ApiException(:final message) => message,
  ApiConnectionException(:final message) => "Can't reach the server. $message",
  _ => '$error',
};
