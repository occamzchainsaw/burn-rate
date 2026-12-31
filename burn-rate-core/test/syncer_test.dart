import 'package:burn_rate_api/burn_rate_api.dart' as api;
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const _apiKey = 'test-api-key-0123456789012345678';

/// The real API on an in-memory database, called without a network.
class _Server {
  Database db = api.openDatabase(':memory:');

  bool isReachable = true;

  /// The server does what it's asked, but its answer never arrives.
  bool losesAnswers = false;

  /// Called before a request reaches the server
  void Function(http.Request request) onRequest = (_) {};

  final requests = <String>[];

  late final client = BurnRateClient(
    Uri.parse('https://server.test'),
    apiKey: _apiKey,
    httpClient: MockClient((request) async {
      if (!isReachable) throw http.ClientException('Connection refused');
      onRequest(request);
      final handler = api.buildHandler(
        api.SqliteTransactionRepository(db),
        api.SqliteCategoryRepository(db),
        readSyncState: () => api.readSyncState(db),
        apiKey: _apiKey,
        logging: false,
      );
      final response = await handler(
        shelf.Request(
          request.method,
          request.url,
          headers: request.headers,
          body: request.body,
        ),
      );
      requests.add('${request.method} ${response.statusCode}');
      if (losesAnswers) throw http.ClientException('Connection reset');
      return http.Response(
        await response.readAsString(),
        response.statusCode,
        headers: response.headers,
      );
    }),
  );
}

class _Device {
  _Device(_Server server) : _server = server;

  final _Server _server;
  final store = LocalStore(sqlite3.openInMemory());

  Future<void> sync() => Syncer(_server.client, store).sync();

  Category addCategory(String name) => store.saveCategory(
    CategoryDraft(name: name, type: TransactionType.expense),
  );

  Category rename(Category category, String name) => store.saveCategory(
    CategoryDraft(name: name, type: category.type),
    id: category.id,
  );

  Transaction spend(Category category, int amount, {String? id}) =>
      store.saveTransaction(
        TransactionDraft(
          type: category.type,
          amount: amount,
          currency: 'PLN',
          categoryId: category.id,
          date: DateTime.utc(2026, 12, 30),
        ),
        id: id,
      );

  List<int> get amounts =>
      [for (final t in store.transactions()) t.amount]..sort();
  List<String> get categoryNames => [
    for (final c in store.categories()) c.name,
  ];

  /// Every transaction with the name of its category
  Set<String> get entries => {
    for (final t in store.transactions())
      '${store.categoryById(t.categoryId)?.name} ${t.amount}',
  };
}

void main() {
  late _Server server;
  late _Device phone;
  late _Device desktop;

  setUp(() {
    server = _Server();
    phone = _Device(server);
    desktop = _Device(server);
  });

  test('entries made without a server reach the other device later', () async {
    server.isReachable = false;
    phone.spend(phone.addCategory('Food'), 2350);
    await expectLater(phone.sync(), throwsA(isA<ApiConnectionException>()));
    expect(phone.amounts, [2350]);
    expect(phone.store.pendingChanges(), hasLength(2));
    expect(phone.store.syncedAt, isNull);

    server.isReachable = true;
    await phone.sync();
    expect(phone.store.pendingChanges(), isEmpty);
    expect(phone.store.syncedAt, isNotNull);
    await desktop.sync();
    expect(desktop.entries, {'Food 2350'});
  });

  test('sends nothing and gets nothing when nothing has changed', () async {
    phone.spend(phone.addCategory('Food'), 100);
    await phone.sync();
    server.requests.clear();

    await phone.sync();
    expect(server.requests, ['GET 304']);
  });

  test('a repeated save is no duplicate', () async {
    await phone.sync();
    final food = phone.addCategory('Food');
    phone.spend(food, 100);

    for (var i = 0; i < 3; i++) {
      server.losesAnswers = true;
      await expectLater(phone.sync(), throwsA(isA<ApiConnectionException>()));
    }
    server.losesAnswers = false;
    await phone.sync();
    expect(await server.client.transactions.list(), hasLength(1));
    expect(phone.entries, {'Food 100'});
  });

  test('the last device to sync wins', () async {
    final food = phone.addCategory('Food');
    final lunch = phone.spend(food, 100);
    final taxi = phone.spend(food, 500);
    await phone.sync();
    await desktop.sync();

    phone.spend(food, 200, id: lunch.id);
    desktop.spend(food, 300, id: lunch.id);
    phone.store.deleteTransaction(taxi.id);
    desktop.spend(food, 600, id: taxi.id);
    await phone.sync();
    await desktop.sync();
    await phone.sync();
    expect(phone.amounts, [300, 600]);
    expect(desktop.amounts, [300, 600]);

    desktop.spend(food, 700, id: taxi.id);
    phone.store.deleteTransaction(taxi.id);
    await desktop.sync();
    await phone.sync();
    await desktop.sync();
    expect(phone.amounts, [300]);
    expect(desktop.amounts, [300]);
  });

  test('keeps a change that is made during the sync', () async {
    final food = phone.addCategory('Food');
    final lunch = phone.spend(food, 100);

    server.onRequest = (request) {
      if (request.method != 'PUT' || !request.url.path.contains(lunch.id)) {
        return;
      }
      server.onRequest = (_) {};
      phone.spend(food, 200, id: lunch.id);
      phone.spend(food, 50);
    };
    await phone.sync();
    expect(phone.amounts, [50, 200]);
    expect(phone.store.pendingChanges(), hasLength(2));

    await phone.sync();
    await desktop.sync();
    expect(desktop.amounts, [50, 200]);
  });

  group('categories', () {
    test('added on both devices become one', () async {
      desktop.spend(desktop.addCategory('Food'), 100);
      await desktop.sync();

      phone.spend(phone.addCategory('food'), 200);
      await phone.sync();
      await desktop.sync();

      expect(phone.entries, {'Food 100', 'Food 200'});
      expect(desktop.entries, phone.entries);
      expect(phone.categoryNames, ['Food']);
      expect(phone.store.problem, isNull);
    });

    test('come back when another device still used them', () async {
      final food = phone.addCategory('Food');
      await phone.sync();
      await desktop.sync();
      desktop.store.deleteCategory(food.id);
      await desktop.sync();

      phone.spend(food, 100);
      await phone.sync();
      await desktop.sync();
      expect(phone.entries, {'Food 100'});
      expect(desktop.entries, {'Food 100'});
      expect(phone.store.pendingChanges(), isEmpty);
    });

    test("aren't deleted while another device uses them", () async {
      final food = phone.addCategory('Food');
      await phone.sync();
      await desktop.sync();
      desktop.spend(food, 100);
      phone.store.deleteCategory(food.id);
      await desktop.sync();

      await phone.sync();
      expect(phone.entries, {'Food 100'});
      expect(phone.store.pendingChanges(), isEmpty);
      expect(phone.store.problem, contains('still exist'));
    });

    test('keep their name when the new one is taken meanwhile', () async {
      final eating = phone.addCategory('Eating');
      phone.spend(eating, 100);
      await phone.sync();
      await desktop.sync();
      desktop.spend(desktop.addCategory('Food'), 200);
      await desktop.sync();

      phone.rename(eating, 'Food');
      await phone.sync();
      expect(phone.entries, {'Eating 100', 'Food 200'});
      expect(phone.store.problem, contains("'Food' already exists"));
    });

    test('can take a name that another change frees', () async {
      final old = phone.addCategory('Food');
      final eating = phone.addCategory('Eating');
      await phone.sync();

      phone.rename(old, 'Groceries');
      phone.rename(eating, 'Food');
      // Changed last, so it's sent after the category that needs its name.
      phone.rename(old, 'Shopping');
      await phone.sync();
      await desktop.sync();
      expect(desktop.categoryNames, ['Food', 'Shopping']);
      expect(phone.store.problem, isNull);
    });
  });

  group('another database', () {
    late Category food;

    setUp(() async {
      food = phone.addCategory('Food');
      phone.spend(food, 100);
      await phone.sync();
    });

    test('changes nothing until the user decides', () async {
      server.db = api.openDatabase(':memory:');
      phone.spend(food, 200);

      await expectLater(phone.sync(), throwsA(isA<OtherDatabaseException>()));
      expect(phone.amounts, [100, 200]);
      expect(await server.client.transactions.list(), isEmpty);
    });

    test('can be filled from the phone', () async {
      server.db = api.openDatabase(':memory:');
      phone.store.uploadEverything();
      await phone.sync();
      await desktop.sync();
      expect(desktop.entries, {'Food 100'});
    });

    test('can replace what the phone has', () async {
      server.db = api.openDatabase(':memory:');
      desktop.spend(desktop.addCategory('Rent'), 900);
      await desktop.sync();

      phone.store.clear();
      await phone.sync();
      expect(phone.entries, {'Rent 900'});
      expect(phone.categoryNames, ['Rent']);
    });

    test('includes an older state of the same one', () async {
      final backup = api.openDatabase(':memory:');
      await server.db.backup(backup).drain<void>();
      phone.spend(food, 200);
      await phone.sync();

      server.db = backup;
      await expectLater(phone.sync(), throwsA(isA<OtherDatabaseException>()));
      expect(phone.amounts, [100, 200]);
    });
  });

  test('a wrong key stops the sync and keeps everything', () async {
    phone.addCategory('Food');
    final wrong = BurnRateClient(
      Uri.parse('https://server.test'),
      apiKey: 'wrong',
      httpClient: MockClient(
        (_) async => http.Response(
          '{"error": "Unauthorised"}',
          401,
          headers: {apiVersionHeader: '$apiVersion'},
        ),
      ),
    );
    await expectLater(
      Syncer(wrong, phone.store).sync(),
      throwsA(isA<ApiException>()),
    );
    expect(phone.store.pendingChanges(), hasLength(1));
  });
}
