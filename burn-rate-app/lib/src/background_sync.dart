import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:workmanager/workmanager.dart';

import 'connection.dart';
import 'device.dart';

final _whenOnline = Constraints(networkType: NetworkType.connected);

/// Has Android sync about every 15 minutes, also while the app is closed.
/// Android doesn't allow it more often.
Future<void> startPeriodicSync() async {
  if (!isAndroid) return;
  await Workmanager().initialize(runBackgroundSync);
  await Workmanager().registerPeriodicTask(
    'periodic-sync',
    'sync',
    constraints: _whenOnline,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

/// Syncs as soon as there is a network, and again later while the server
/// can't be reached.
Future<void> syncInBackground() async {
  if (!isAndroid) return;
  await Workmanager().initialize(runBackgroundSync);
  await Workmanager().registerOneOffTask(
    'sync-now',
    'sync',
    constraints: _whenOnline,
    existingWorkPolicy: ExistingWorkPolicy.replace,
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(seconds: 30),
  );
}

/// Android starts this without the app.
@pragma('vm:entry-point')
void runBackgroundSync() => Workmanager().executeTask((_, _) => _sync());

/// Returns false if it should be tried again.
Future<bool> _sync() async {
  final connection = await const ConnectionStore().load();
  if (connection == null) return true;

  final store = await openStore();
  final client = BurnRateClient(connection.url, apiKey: connection.apiKey);
  try {
    await Syncer(client, store).sync();
    return true;
  } on ApiConnectionException {
    return false;
  } on Exception {
    // Needs the user. The app shows it at its own sync.
    return true;
  } finally {
    client.close();
    store.close();
  }
}
