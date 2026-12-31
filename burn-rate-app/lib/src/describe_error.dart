import 'package:burn_rate_core/burn_rate_core.dart';

import 'updater.dart';

String describeError(Object error) => switch (error) {
  ApiException(statusCode: 401) => 'The server rejected the API key.',
  ApiException(:final message) => message,
  ApiConnectionException(:final message) => "Can't reach the server. $message",
  ServerTooOldException() =>
    'The server is older than this app and needs an update.',
  StoreException(:final message) => message,
  OtherDatabaseException() =>
    'The server has other or older data than at the last sync.',
  _ => '$error',
};

/// What there is to say about a newer version, or about the lack of one
String describeUpdate(Updater updater) {
  if (updater.isChecking) return 'Looking for a newer version…';
  final version = updater.available?.version;
  final progress = updater.progress;
  if (progress != null) {
    return 'Downloading version $version, ${(progress * 100).round()} %';
  }
  if (updater.error != null) {
    return version == null
        ? "Couldn't ask GitHub for a newer version."
        : "Updating to version $version didn't work. Try again.";
  }
  if (version != null) {
    return updater.hasFailed
        ? "Version $version couldn't be installed. Download it instead."
        : 'Version $version is available.';
  }
  return updater.checkedAt == null ? '' : 'This is the newest version.';
}
