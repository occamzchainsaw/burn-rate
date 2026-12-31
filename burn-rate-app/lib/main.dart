import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/connection.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const store = ConnectionStore();
  Connection? connection;
  Object? loadError;
  try {
    connection = await store.load();
  } on Exception catch (e) {
    // For example, no keyring service on Linux. The settings page shows it.
    loadError = e;
  }

  runApp(
    BurnRateApp(store: store, connection: connection, loadError: loadError),
  );
}
