import 'dart:async';

import 'package:burn_rate_app/src/ledger.dart';
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;
  late BurnRateClient client;
  late Ledger ledger;

  setUp(() {
    server = FakeServer();
    client = server.connect(testConnection);
    ledger = Ledger(
      LocalStore(sqlite3.openInMemory()),
      month: DateTime(2026, 12, 31),
      client: client,
    );
  });

  tearDown(() => ledger.dispose());

  Category addCategory(String name) => ledger.saveCategory(
    CategoryDraft(name: name, type: TransactionType.expense),
  );

  TransactionDraft spending(Category category, int amount, DateTime date) =>
      TransactionDraft(
        type: TransactionType.expense,
        amount: amount,
        currency: 'PLN',
        categoryId: category.id,
        date: date,
      );

  test('shows what was saved at once and syncs it afterwards', () async {
    final food = addCategory('Food');
    ledger.saveTransaction(spending(food, 100, DateTime.utc(2026, 11, 3)));

    expect(ledger.month, DateTime.utc(2026, 11));
    expect(ledger.transactions.single.amount, 100);
    expect(ledger.pendingIds, hasLength(2));
    expect(ledger.isSyncing, isTrue);

    await ledger.sync();
    expect(ledger.isSyncing, isFalse);
    expect(ledger.pendingIds, isEmpty);
    expect(await client.transactions.list(), hasLength(1));
  });

  test('a change during a sync is sent by the next one', () async {
    final food = addCategory('Food');
    final answer = Completer<void>();
    server.hold = answer.future;
    final running = ledger.sync();
    await Future<void>.delayed(Duration.zero);
    ledger.saveTransaction(spending(food, 100, DateTime.utc(2026, 12, 1)));
    answer.complete();

    await running;
    expect(ledger.syncError, isNull);
    expect(ledger.pendingIds, isEmpty);
    expect(await client.transactions.list(), hasLength(1));
  });

  test('keeps the error of the last sync until one succeeds', () async {
    server.isReachable = false;
    addCategory('Food');
    await ledger.sync();
    expect(ledger.syncError, isA<ApiConnectionException>());
    expect(ledger.syncedAt, isNull);

    server.isReachable = true;
    await ledger.sync();
    expect(ledger.syncError, isNull);
    expect(ledger.syncedAt, isNotNull);
  });

  test('puts the categories that are used most first', () {
    final rent = addCategory('Rent');
    addCategory('Books');
    final food = addCategory('Food');
    for (final category in [rent, food, food]) {
      ledger.saveTransaction(
        spending(category, 100, DateTime.utc(2026, 12, 1)),
      );
    }

    expect(
      [for (final c in ledger.categoriesByUse(TransactionType.expense)) c.name],
      ['Food', 'Rent', 'Books'],
    );
    expect(ledger.categoriesByUse(TransactionType.income), isEmpty);
  });

  test('does nothing after it was disposed', () async {
    final other = Ledger(
      LocalStore(sqlite3.openInMemory()),
      month: DateTime(2026),
      client: client,
    );
    final running = other.sync();
    other.dispose();
    await running;
  });
}
