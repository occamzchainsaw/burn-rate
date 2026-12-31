import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/background_sync.dart';
import 'src/connection.dart';
import 'src/desktop_update.dart';
import 'src/device.dart';
import 'src/ledger.dart';
import 'src/transaction_sheet.dart';
import 'src/updater.dart';

Future<void> main(List<String> arguments) async {
  if (arguments case [installArgument, final folder]) {
    return installTo(Directory(folder));
  }
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Google Sans Flex'], text);
  });

  final store = await openStore();
  const connections = ConnectionStore();
  Connection? connection;
  Object? loadError;
  try {
    connection = await connections.load();
  } on Exception catch (e) {
    // For example, no keyring service on Linux. The settings page shows it.
    loadError = e;
  }

  runApp(
    BurnRateApp(
      store: store,
      connections: connections,
      updater: Updater(hasFailed: arguments.contains(installFailedArgument)),
      connection: connection,
      loadError: loadError,
      // On Linux this fails without NetworkManager. Computers can do without:
      // the app syncs every minute anyway.
      networkChanges: isAndroid
          ? Connectivity().onConnectivityChanged
          : const Stream.empty(),
    ),
  );
  unawaited(startPeriodicSync());
}

/// Android starts this for the quick-add tile, in a window over other apps.
@pragma('vm:entry-point')
Future<void> quickAdd() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ledger = Ledger(await openStore(), month: DateTime.now());

  runApp(
    BurnRateMaterialApp(
      home: QuickAddPage(
        ledger: ledger,
        onClose: ([saved]) async {
          if (saved == null) return AndroidHost.closeQuickAdd();
          await syncInBackground();
          await AndroidHost.closeQuickAdd(
            message: '$saved\nSyncs when the server is reachable.',
          );
        },
      ),
    ),
  );
}
