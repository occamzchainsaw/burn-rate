import 'dart:async';
import 'dart:io';

import 'package:burn_rate_api/burn_rate_api.dart' as api;
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

const _validApiKey = 'dev-key-not-secret-0000000000000';

void main() {
  _runIntegrationSuite('BurnRateClient <-> burn_rate_api (in-memory)', () {
    return (
      api.InMemoryTransactionRepository(),
      api.InMemoryCategoryRepository(),
      () => const api.SyncState('test', 1),
      () {},
    );
  });

  _runIntegrationSuite('BurnRateClient <-> burn_rate_api (sqlite)', () {
    final db = api.openDatabase(':memory:');
    return (
      api.SqliteTransactionRepository(db),
      api.SqliteCategoryRepository(db),
      () => api.readSyncState(db),
      db.close,
    );
  });

  test('throws ApiConnectionException when server is unreachable', () async {
    // Reserve and immediately release an ephemeral port so nothing listens on it.
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = socket.port;
    await socket.close();

    final unreachableClient = BurnRateClient(
      Uri.parse('http://127.0.0.1:$closedPort'),
      apiKey: _validApiKey,
    );
    addTearDown(unreachableClient.close);

    await expectLater(
      () => unreachableClient.categories.list(),
      throwsA(isA<ApiConnectionException>()),
    );
  });
}

void _runIntegrationSuite(
  String suiteName,
  (
    api.TransactionRepository,
    api.CategoryRepository,
    api.SyncState Function() readSyncState,
    FutureOr<void> Function() dispose,
  )
  Function()
  createRepos,
) {
  group(suiteName, () {
    late HttpServer server;
    late Uri baseUrl;
    late BurnRateClient client;
    late FutureOr<void> Function() disposeRepos;

    setUp(() async {
      final (transactionsRepo, categoriesRepo, readSyncState, dispose) =
          createRepos();
      disposeRepos = dispose;
      final handler = api.buildHandler(
        transactionsRepo,
        categoriesRepo,
        readSyncState: readSyncState,
        apiKey: _validApiKey,
        logging: false,
      );
      server = await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0);
      baseUrl = Uri.parse('http://127.0.0.1:${server.port}');
      client = BurnRateClient(baseUrl, apiKey: _validApiKey);
    });

    tearDown(() async {
      client.close();
      await server.close(force: true);
      await disposeRepos();
    });

    test('rejects missing or wrong API key with 401 ApiException', () async {
      final unauthenticated = BurnRateClient(baseUrl);
      final wrongKey = BurnRateClient(baseUrl, apiKey: 'wrong-key');
      addTearDown(() {
        unauthenticated.close();
        wrongKey.close();
      });

      await expectLater(
        () => unauthenticated.categories.list(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.message, 'message', 'Unauthorised'),
        ),
      );

      await expectLater(
        () => wrongKey.categories.create(
          const CategoryDraft(name: 'Food', type: TransactionType.expense),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.message, 'message', 'Unauthorised'),
        ),
      );
    });

    test('categories full CRUD lifecycle and filtering', () async {
      expect(await client.categories.list(), isEmpty);

      final food = await client.categories.create(
        const CategoryDraft(
          name: '  Groceries  ',
          type: TransactionType.expense,
        ),
      );
      expect(food.name, 'Groceries');
      expect(food.type, TransactionType.expense);

      final salary = await client.categories.create(
        const CategoryDraft(name: 'Salary', type: TransactionType.income),
      );

      final fetched = await client.categories.getById(food.id);
      expect(fetched.id, food.id);
      expect(fetched.name, 'Groceries');

      final expenses = await client.categories.list(
        type: TransactionType.expense,
      );
      expect(expenses.map((c) => c.id), [food.id]);

      final incomes = await client.categories.list(
        type: TransactionType.income,
      );
      expect(incomes.map((c) => c.id), [salary.id]);

      final updated = await client.categories.put(
        food.id,
        const CategoryDraft(name: 'Supermarket', type: TransactionType.expense),
      );
      expect(updated.id, food.id);
      expect(updated.name, 'Supermarket');

      await client.categories.delete(food.id);
      await expectLater(
        () => client.categories.getById(food.id),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404),
        ),
      );
    });

    test('transactions full CRUD lifecycle, sorting, and filtering', () async {
      final food = await client.categories.create(
        const CategoryDraft(name: 'Food', type: TransactionType.expense),
      );
      final rent = await client.categories.create(
        const CategoryDraft(name: 'Rent', type: TransactionType.expense),
      );
      final salary = await client.categories.create(
        const CategoryDraft(name: 'Salary', type: TransactionType.income),
      );

      final t3 = await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: 4599,
          currency: 'PLN',
          categoryId: food.id,
          date: DateTime(2026, 11, 20),
          note: 'Biedronka',
        ),
      );
      final t1 = await client.transactions.create(
        TransactionDraft(
          type: TransactionType.income,
          amount: 500000,
          currency: 'PLN',
          categoryId: salary.id,
          date: DateTime(2026, 11, 1),
        ),
      );
      final t2 = await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: 200000,
          currency: 'PLN',
          categoryId: rent.id,
          date: DateTime(2026, 11, 10),
          note: 'November rent',
        ),
      );

      final all = await client.transactions.list();
      expect(all.map((t) => t.id), [t1.id, t2.id, t3.id]);

      final fetched = await client.transactions.getById(t3.id);
      expect(fetched.amount, 4599);
      expect(fetched.note, 'Biedronka');
      expect(fetched.date, DateTime.utc(2026, 11, 20));

      final dateRange = await client.transactions.list(
        from: DateTime(2026, 11, 5),
        to: DateTime(2026, 11, 15),
      );
      expect(dateRange.map((t) => t.id), [t2.id]);

      final byCategory = await client.transactions.list(categoryId: food.id);
      expect(byCategory.map((t) => t.id), [t3.id]);

      final byType = await client.transactions.list(
        type: TransactionType.income,
      );
      expect(byType.map((t) => t.id), [t1.id]);

      final replaced = await client.transactions.put(
        t3.id,
        TransactionDraft(
          type: TransactionType.expense,
          amount: 5100,
          currency: 'EUR',
          categoryId: food.id,
          date: DateTime(2026, 11, 21),
          note: 'Updated shop',
        ),
      );
      expect(replaced.amount, 5100);
      expect(replaced.currency, 'EUR');
      expect(replaced.note, 'Updated shop');

      await client.transactions.delete(t3.id);
      await expectLater(
        () => client.transactions.getById(t3.id),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404),
        ),
      );
    });

    test('surfaces server 400 validation and 409 conflict errors', () async {
      final expenseCat = await client.categories.create(
        const CategoryDraft(name: 'Coffee', type: TransactionType.expense),
      );

      // Invalid amount -> 400
      await expectLater(
        () => client.transactions.create(
          TransactionDraft(
            type: TransactionType.expense,
            amount: 0,
            currency: 'PLN',
            categoryId: expenseCat.id,
            date: DateTime(2026, 11, 22),
          ),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      // Category type mismatch -> 400
      await expectLater(
        () => client.transactions.create(
          TransactionDraft(
            type: TransactionType.income,
            amount: 1000,
            currency: 'PLN',
            categoryId: expenseCat.id,
            date: DateTime(2026, 11, 22),
          ),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      // Non-existent category -> 400
      await expectLater(
        () => client.transactions.create(
          TransactionDraft(
            type: TransactionType.expense,
            amount: 1000,
            currency: 'PLN',
            categoryId: 'does-not-exist',
            date: DateTime(2026, 11, 22),
          ),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      final tx = await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: 1800,
          currency: 'PLN',
          categoryId: expenseCat.id,
          date: DateTime(2026, 11, 22),
        ),
      );

      // Rename still works while transactions reference the category
      final renamed = await client.categories.put(
        expenseCat.id,
        const CategoryDraft(name: 'Cafes', type: TransactionType.expense),
      );
      expect(renamed.name, 'Cafes');

      // Changing category type with dependent transactions -> 409
      await expectLater(
        () => client.categories.put(
          expenseCat.id,
          const CategoryDraft(name: 'Cafes', type: TransactionType.income),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // Deleting category with dependent transactions -> 409
      await expectLater(
        () => client.categories.delete(expenseCat.id),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // Removing dependent transaction unblocks category deletion
      await client.transactions.delete(tx.id);
      await client.categories.delete(expenseCat.id);
    });

    test('integrates API data with summaries and MoneyFormat', () async {
      final money = MoneyFormat(locale: 'en_US', currencyName: 'USD');
      final groceries = await client.categories.create(
        const CategoryDraft(name: 'Groceries', type: TransactionType.expense),
      );
      final transit = await client.categories.create(
        const CategoryDraft(name: 'Transit', type: TransactionType.expense),
      );

      await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: money.parse('45.99')!,
          currency: 'USD',
          categoryId: groceries.id,
          date: DateTime(2026, 11, 18),
        ),
      );
      await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: money.parse('14.01')!,
          currency: 'USD',
          categoryId: groceries.id,
          date: DateTime(2026, 11, 19),
        ),
      );
      await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: money.parse('12.50')!,
          currency: 'USD',
          categoryId: transit.id,
          date: DateTime(2026, 11, 20),
        ),
      );

      final expenses = await client.transactions.list(
        type: TransactionType.expense,
      );
      final totals = totalsByCategory(expenses);
      final byId = {for (final item in totals) item.categoryId: item.total};

      expect(byId[groceries.id], 6000);
      expect(byId[transit.id], 1250);
      expect(
        money.format(totalForCategory(expenses, groceries.id, 'USD').total),
        r'$60.00',
      );
      expect(
        money.format(totalForCategory(expenses, transit.id, 'USD').total),
        r'$12.50',
      );
    });
  });
}
