import 'dart:async';

import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:material_ui/material_ui.dart';

import 'connection.dart';
import 'ledger.dart';
import 'month_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'updater.dart';

typedef ClientFactory = BurnRateClient Function(Connection connection);

BurnRateClient httpClient(Connection connection) =>
    BurnRateClient(connection.url, apiKey: connection.apiKey);

class BurnRateApp extends StatefulWidget {
  const BurnRateApp({
    required this.store,
    required this.connections,
    required this.updater,
    this.connection,
    this.loadError,
    this.createClient = httpClient,
    this.networkChanges = const Stream.empty(),
    super.key,
  });

  final LocalStore store;
  final ConnectionStore connections;
  final Updater updater;

  /// Null until the user has entered one
  final Connection? connection;

  /// Why the stored connection couldn't be read
  final Object? loadError;

  final ClientFactory createClient;

  /// Has an event whenever the device joins or leaves a network
  final Stream<void> networkChanges;

  @override
  State<BurnRateApp> createState() => _BurnRateAppState();
}

class _BurnRateAppState extends State<BurnRateApp> {
  late final Ledger _ledger;
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<void> _networkChanges;
  late final Timer _timer;
  Connection? _connection;
  BurnRateClient? _client;

  @override
  void initState() {
    super.initState();
    _ledger = Ledger(widget.store, month: DateTime.now());
    if (widget.connection case final connection?) _use(connection);

    // The quick-add pop-up may have saved something meanwhile.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _networkChanges = widget.networkChanges.listen((_) => _ledger.sync());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      _ledger.sync();
      widget.updater.checkIfDue();
    });
    widget.updater.checkIfDue();
  }

  @override
  void dispose() {
    _timer.cancel();
    _networkChanges.cancel();
    _lifecycle.dispose();
    _ledger.dispose();
    _client?.close();
    super.dispose();
  }

  void _refresh() {
    _ledger.reload();
    _ledger.sync();
    widget.updater.checkIfDue();
  }

  void _use(Connection connection) {
    _client?.close();
    _connection = connection;
    final client = _client = widget.createClient(connection);
    _ledger.connect(client);
  }

  /// Proves that the server accepts [connection] before storing it.
  Future<void> _connect(Connection connection) async {
    final client = widget.createClient(connection);
    try {
      await client.categories.list();
    } finally {
      client.close();
    }
    await widget.connections.save(connection);
    if (mounted) setState(() => _use(connection));
  }

  Widget _settings() => SettingsPage(
    ledger: _ledger,
    updater: widget.updater,
    onConnect: _connect,
    connection: _connection,
    storageError: widget.loadError,
  );

  @override
  Widget build(BuildContext context) => BurnRateMaterialApp(
    home: _connection == null
        ? _settings()
        : MonthPage(
            ledger: _ledger,
            updater: widget.updater,
            openSettings: (context) =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => _settings())),
          ),
  );
}

/// What the app and the quick-add pop-up have in common
class BurnRateMaterialApp extends StatelessWidget {
  const BurnRateMaterialApp({required this.home, super.key});

  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Burn Rate',
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: darkTheme,
    // English texts with day-month order and weeks that start on Monday.
    locale: const Locale('en', 'GB'),
    supportedLocales: const [Locale('en', 'GB')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}
