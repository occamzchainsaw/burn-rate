import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Connection {
  const Connection({required this.url, required this.apiKey});

  final Uri url;
  final String apiKey;
}

/// Keeps the connection in the system's secure storage: Android Keystore,
/// libsecret on Linux, Credential Manager on Windows.
class ConnectionStore {
  const ConnectionStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _urlKey = 'server_url';
  static const _apiKeyKey = 'api_key';

  Future<Connection?> load() async {
    final url = await _storage.read(key: _urlKey);
    final apiKey = await _storage.read(key: _apiKeyKey);
    if (url == null || apiKey == null) return null;
    return Connection(url: Uri.parse(url), apiKey: apiKey);
  }

  Future<void> save(Connection connection) async {
    await _storage.write(key: _urlKey, value: '${connection.url}');
    await _storage.write(key: _apiKeyKey, value: connection.apiKey);
  }
}

/// Null unless [input] is an http(s) address without a path.
Uri? parseServerUrl(String input) {
  final url = Uri.tryParse(input.trim());
  if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
    return null;
  }
  if (url.host.isEmpty || url.hasQuery || url.hasFragment) return null;
  if (url.path.isNotEmpty && url.path != '/') return null;
  return url.replace(path: '');
}
