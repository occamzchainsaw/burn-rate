import 'package:burn_rate_app/src/connection.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseServerUrl accepts http(s) addresses without a path', () {
    for (final (input, expected) in [
      ('https://server.example.ts.net', 'https://server.example.ts.net'),
      (' https://server.example.ts.net/ ', 'https://server.example.ts.net'),
      ('http://localhost:8080', 'http://localhost:8080'),
    ]) {
      expect('${parseServerUrl(input)}', expected);
    }
    for (final invalid in [
      '',
      'server.example.ts.net',
      'localhost:8080',
      'ftp://server',
      'https://',
      'https://server/api/v1',
      'https://server?x=1',
    ]) {
      expect(parseServerUrl(invalid), isNull, reason: 'Input: "$invalid"');
    }
  });

  test('ConnectionStore returns what it saved, or null', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const store = ConnectionStore();
    expect(await store.load(), isNull);

    await store.save(
      Connection(url: Uri.parse('http://localhost:8080'), apiKey: 'key'),
    );

    final loaded = await store.load();
    expect('${loaded!.url}', 'http://localhost:8080');
    expect(loaded.apiKey, 'key');
  });
}
