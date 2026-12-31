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

    expect(ledger.from, DateTime.utc(2026, 11));
    expect(ledger.to, DateTime.utc(2026, 11, 30));
    expect(ledger.transactions.single.amount, 100);
    expect(ledger.pendingIds, hasLength(2));
    expect(ledger.isSyncing, isTrue);

    await ledger.sync();
    expect(ledger.isSyncing, isFalse);
    expect(ledger.pendingIds, isEmpty);
    expect(await client.transactions.list(), hasLength(1));
  });

  test('leaves out months without transactions', () {
    final now = DateTime.now();
    final current = DateTime.utc(now.year, now.month);
    final old = DateTime.utc(now.year - 1, 3);
    final older = DateTime.utc(now.year - 2, 7);
    final food = addCategory('Food');
    final rent = addCategory('Rent');
    ledger
      ..saveTransaction(spending(rent, 1, old))
      ..saveTransaction(spending(food, 2, older));

    expect(ledger.from, older);
    expect(ledger.previousMonth, isNull);
    expect(ledger.nextMonth, old);
    ledger.showMonth(old);
    expect(ledger.previousMonth, older);
    expect(ledger.nextMonth, current, reason: 'is there without transactions');
    ledger.showMonth(current);
    expect(ledger.previousMonth, old);
    expect(ledger.nextMonth, isNull);

    ledger.filter(from: ledger.from, to: ledger.to, categoryIds: {food.id});
    expect(ledger.previousMonth, older, reason: 'the other one has no food');
  });

  test('filters by dates and categories', () {
    final food = addCategory('Food');
    final rent = addCategory('Rent');
    ledger
      ..saveTransaction(spending(food, 1, DateTime.utc(2026, 11, 30)))
      ..saveTransaction(spending(rent, 2, DateTime.utc(2026, 12, 1)))
      ..saveTransaction(spending(food, 3, DateTime.utc(2026, 12, 5)))
      ..saveTransaction(spending(food, 4, DateTime.utc(2026, 12, 6)));
    List<int> amounts() => [for (final t in ledger.transactions) t.amount];
    expect(amounts(), [4, 3, 2]);
    expect(ledger.isFiltered, isFalse);

    final from = DateTime.utc(2026, 11, 30);
    final to = DateTime.utc(2026, 12, 5);
    ledger.filter(from: from, to: to, categoryIds: {});
    expect(amounts(), [3, 2, 1]);
    expect(ledger.isMonth, isFalse);
    expect(ledger.isFiltered, isTrue);
    ledger.filter(from: from, to: to, categoryIds: {food.id});
    expect(amounts(), [3, 1]);

    ledger.clearFilter();
    expect(ledger.from, DateTime.utc(2026, 12));
    expect(amounts(), [4, 3, 2]);
    expect(ledger.isFiltered, isFalse);
  });

  test('a saved transaction is always shown', () {
    final food = addCategory('Food');
    final rent = addCategory('Rent');
    void filter() => ledger.filter(
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 5),
      categoryIds: {food.id},
    );

    filter();
    ledger.saveTransaction(spending(food, 1, DateTime.utc(2026, 12, 5)));
    expect(ledger.transactions.single.amount, 1);
    expect(ledger.isMonth, isFalse, reason: 'the filter fits, so it stays');
    expect(ledger.categoryIds, {food.id});

    ledger.saveTransaction(spending(rent, 2, DateTime.utc(2026, 12, 6)));
    expect(ledger.transactions.first.amount, 2);
    expect(ledger.isFiltered, isFalse);
  });

  test('a deleted category leaves the filter', () {
    final food = addCategory('Food');
    ledger
      ..filter(from: ledger.from, to: ledger.to, categoryIds: {food.id})
      ..deleteCategory(food.id);
    expect(ledger.isFiltered, isFalse);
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
