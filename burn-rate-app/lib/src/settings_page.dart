import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import 'categories_page.dart';
import 'connection.dart';
import 'describe_error.dart';
import 'device.dart';
import 'dialogs.dart';
import 'ledger.dart';
import 'page_body.dart';
import 'updater.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    required this.ledger,
    required this.updater,
    required this.onConnect,
    this.connection,
    this.storageError,
    super.key,
  });

  final Ledger ledger;
  final Updater updater;

  /// Tests and stores a connection. Throws if either fails.
  final Future<void> Function(Connection connection) onConnect;

  /// Null at the first start, when this is the only page
  final Connection? connection;

  /// Why the stored connection couldn't be read
  final Object? storageError;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      child: Column(
        children: [
          const PageTitle('Settings'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                if (connection != null) ...[
                  _SyncStatus(ledger),
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 20),
                ],
                _ServerForm(
                  onConnect: onConnect,
                  current: connection,
                  storageError: storageError,
                ),
                if (connection != null) ...[
                  const SizedBox(height: 24),
                  const Divider(),
                  _Link(
                    title: 'Categories',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CategoriesPage(ledger: ledger),
                      ),
                    ),
                  ),
                  const Divider(),
                  if (isAndroid) ...[
                    _Link(
                      title: 'Quick add tile',
                      subtitle: 'Put it in the panel at the top of the phone',
                      onTap: () => _offerTile(context),
                    ),
                    const Divider(),
                  ],
                  const SizedBox(height: 20),
                  _Version(updater),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _offerTile(BuildContext context) async {
    final offer = await AndroidHost.offerTile();
    if (offer == TileOffer.answered || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          offer == TileOffer.alreadyThere
              ? 'The tile is already there'
              : 'Add the tile yourself',
        ),
        content: Text(
          offer == TileOffer.alreadyThere
              ? 'Swipe down twice from the top of the screen and look for '
                    'Burn Rate. It can be on a page further to the right.'
              : 'Swipe down twice from the top of the screen, tap the pencil, '
                    'and drag Burn Rate to the tiles you use.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _SyncStatus extends StatelessWidget {
  const _SyncStatus(this.ledger);

  final Ledger ledger;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ledger,
    builder: (context, _) {
      final theme = Theme.of(context);
      final waiting = ledger.pendingIds.length;
      final error = ledger.syncError;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupTitle('Sync'),
          const SizedBox(height: 12),
          Text(switch (error) {
            _ when ledger.isSyncing => 'Syncing…',
            null when ledger.syncedAt == null || waiting > 0 =>
              'Not synced yet',
            null => 'Up to date',
            ApiConnectionException() => 'Server not reachable',
            _ => describeError(error),
          }, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(
            [
              if (waiting > 0 && !ledger.isSyncing)
                '$waiting waiting on this $deviceName.',
              if (ledger.syncedAt case final time?)
                'Last synced ${_moment(time.toLocal())}',
            ].join(' '),
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (error is OtherDatabaseException)
            OutlinedButton(
              onPressed: () => chooseDatabase(context, ledger),
              child: const Text('Decide which data to keep'),
            )
          else
            OutlinedButton(
              onPressed: ledger.isSyncing ? null : ledger.sync,
              child: const Text('Sync now'),
            ),
        ],
      );
    },
  );

  static String _moment(DateTime time) {
    final day = isToday(DateTime.utc(time.year, time.month, time.day))
        ? 'today'
        : 'on ${DateFormat('d MMMM').format(time)}';
    return '$day at ${DateFormat.Hm().format(time)}';
  }
}

class _Version extends StatelessWidget {
  const _Version(this.updater);

  final Updater updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updater,
    builder: (context, _) {
      final theme = Theme.of(context);
      final isBusy = updater.isChecking || updater.progress != null;
      final status = describeUpdate(updater);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GroupTitle('Version'),
          const SizedBox(height: 12),
          Text(
            updater.current.isEmpty
                ? 'Built from the source code'
                : updater.current,
            style: theme.textTheme.titleLarge,
          ),
          if (status.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              status,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
          if (updater.current.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (updater.available == null)
              OutlinedButton(
                onPressed: isBusy ? null : updater.check,
                child: const Text('Check for updates'),
              )
            else
              OutlinedButton(
                onPressed: isBusy ? null : updater.install,
                child: Text(updater.canInstall ? 'Update' : 'Download'),
              ),
          ],
        ],
      );
    },
  );
}

class _ServerForm extends StatefulWidget {
  const _ServerForm({
    required this.onConnect,
    required this.current,
    required this.storageError,
  });

  final Future<void> Function(Connection connection) onConnect;
  final Connection? current;
  final Object? storageError;

  @override
  State<_ServerForm> createState() => _ServerFormState();
}

class _ServerFormState extends State<_ServerForm> {
  final _form = GlobalKey<FormState>();
  late final _url = TextEditingController(
    text: widget.current?.url.toString() ?? '',
  );
  late final _apiKey = TextEditingController(
    text: widget.current?.apiKey ?? '',
  );
  late String? _error = switch (widget.storageError) {
    null => null,
    final error => "Can't read the stored settings. ${describeError(error)}",
  };
  bool _showKey = false;
  bool _isBusy = false;
  bool _isSaved = false;

  @override
  void dispose() {
    _url.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isBusy || !_form.currentState!.validate()) return;
    setState(() {
      _isBusy = true;
      _isSaved = false;
      _error = null;
    });
    try {
      await widget.onConnect(
        Connection(
          url: parseServerUrl(_url.text)!,
          apiKey: _apiKey.text.trim(),
        ),
      );
      _isSaved = true;
    } on Exception catch (e) {
      _error = describeError(e);
    }
    // At first start this page is replaced now.
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Server'),
        const SizedBox(height: 14),
        _Labelled(
          'Address',
          TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              hintText: 'https://server.example.ts.net',
            ),
            validator: (value) => parseServerUrl(value ?? '') == null
                ? 'Enter an address like https://server.example.ts.net'
                : null,
          ),
        ),
        const SizedBox(height: 14),
        _Labelled(
          'API key',
          TextFormField(
            controller: _apiKey,
            obscureText: !_showKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              suffixIcon: IconButton(
                tooltip: _showKey ? 'Hide' : 'Show',
                icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter the BURN_RATE_API_KEY of the server'
                : null,
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 14),
        if (_error case final error?) ErrorText(error),
        OutlinedButton(
          onPressed: _isBusy ? null : _submit,
          child: Text(
            _isBusy
                ? 'Testing…'
                : _isSaved
                ? 'Saved'
                : 'Test and save',
          ),
        ),
      ],
    ),
  );
}

class _Labelled extends StatelessWidget {
  const _Labelled(this.label, this.field);

  final String label;
  final Widget field;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: Text(label, style: Theme.of(context).textTheme.titleMedium),
        ),
        field,
      ],
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link({required this.title, required this.onTap, this.subtitle});

  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    if (subtitle case final subtitle?)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
