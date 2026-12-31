import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:material_ui/material_ui.dart';

import 'connection.dart';
import 'ledger.dart';
import 'month_page.dart';
import 'settings_page.dart';

typedef ClientFactory = BurnRateClient Function(Connection connection);

BurnRateClient _httpClient(Connection connection) =>
    BurnRateClient(connection.url, apiKey: connection.apiKey);

class BurnRateApp extends StatefulWidget {
  const BurnRateApp({
    required this.store,
    this.connection,
    this.loadError,
    this.createClient = _httpClient,
    super.key,
  });

  final ConnectionStore store;

  /// Null until the user has entered one
  final Connection? connection;

  /// Why the stored connection couldn't be read
  final Object? loadError;

  final ClientFactory createClient;

  @override
  State<BurnRateApp> createState() => _BurnRateAppState();
}

class _BurnRateAppState extends State<BurnRateApp> {
  Connection? _connection;
  BurnRateClient? _client;
  Ledger? _ledger;

  @override
  void initState() {
    super.initState();
    if (widget.connection case final connection?) _open(connection);
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  void _open(Connection connection) {
    final client = widget.createClient(connection);
    _connection = connection;
    _client = client;
    _ledger = Ledger(client, month: DateTime.now())..load();
  }

  void _close() {
    _ledger?.dispose();
    _client?.close();
  }

  /// Proves that the server accepts [connection] before storing it.
  Future<void> _connect(Connection connection) async {
    final client = widget.createClient(connection);
    try {
      await client.categories.list();
    } finally {
      client.close();
    }
    await widget.store.save(connection);
    if (!mounted) return;
    setState(() {
      _close();
      _open(connection);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ledger = _ledger;
    return MaterialApp(
      title: 'Burn Rate',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      // English texts with day-month order and weeks that start on Monday.
      locale: const Locale('en', 'GB'),
      supportedLocales: const [Locale('en', 'GB')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ledger == null
          ? SettingsPage(onConnect: _connect, storageError: widget.loadError)
          : MonthPage(
              key: ObjectKey(ledger),
              ledger: ledger,
              openSettings: (context) => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      SettingsPage(current: _connection, onConnect: _connect),
                ),
              ),
            ),
    );
  }

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.deepOrange,
      brightness: brightness,
    ),
  );
}
