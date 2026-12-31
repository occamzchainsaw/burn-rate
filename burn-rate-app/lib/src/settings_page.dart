import 'package:material_ui/material_ui.dart';

import 'connection.dart';
import 'describe_error.dart';
import 'page_body.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.onConnect,
    this.current,
    this.storageError,
    super.key,
  });

  /// Tests and stores a connection. Throws if either fails.
  final Future<void> Function(Connection connection) onConnect;

  final Connection? current;

  /// Why the stored connection couldn't be read
  final Object? storageError;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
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
      _error = null;
    });
    try {
      await widget.onConnect(
        Connection(
          url: parseServerUrl(_url.text)!,
          apiKey: _apiKey.text.trim(),
        ),
      );
      // At first start this page is replaced instead of popped.
      if (mounted) await Navigator.maybePop(context);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Server')),
    body: PageBody(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: 'https://server.example.ts.net',
              ),
              validator: (value) => parseServerUrl(value ?? '') == null
                  ? 'Enter an address like https://server.example.ts.net'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _apiKey,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API key',
                suffixIcon: IconButton(
                  tooltip: _showKey ? 'Hide' : 'Show',
                  icon: Icon(
                    _showKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _showKey = !_showKey),
                ),
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter the BURN_RATE_API_KEY of the server'
                  : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 24),
            if (_error case final error?) ErrorText(error),
            FilledButton(
              onPressed: _isBusy ? null : _submit,
              child: Text(_isBusy ? 'Connecting…' : 'Connect'),
            ),
          ],
        ),
      ),
    ),
  );
}
