import 'dart:io';

import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  late LocalStore store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('burn_rate_store_test_');
    store = LocalStore.open('${directory.path}/store.db');
  });

  tearDown(() {
    store.close();
    directory.deleteSync(recursive: true);
  });

  Category addCategory(
    String name, [
    TransactionType type = TransactionType.expense,
  ]) => store.saveCategory(CategoryDraft(name: name, type: type));

  Transaction addTransaction(
    Category category,
    DateTime date, {
    String? note,
  }) => store.saveTransaction(
    TransactionDraft(
      type: category.type,
      amount: 100,
      currency: 'PLN',
      categoryId: category.id,
      date: date,
      note: note,
    ),
  );

  test('lists categories by name and transactions newest first', () {
    addCategory('rent');
    final food = addCategory('Food');
    addTransaction(food, DateTime.utc(2026, 11, 30), note: 'before');
    addTransaction(food, DateTime.utc(2026, 12, 1), note: 'first day');
    addTransaction(food, DateTime.utc(2026, 12, 31), note: 'last day');
    addTransaction(food, DateTime.utc(2026, 12, 31), note: 'added later');
    addTransaction(food, DateTime.utc(2027, 1, 1), note: 'after');

    expect([for (final c in store.categories()) c.name], ['Food', 'rent']);
    expect(
      [
        for (final t in store.transactions(
          from: DateTime.utc(2026, 12),
          to: DateTime.utc(2026, 12, 31),
        ))
          t.note,
      ],
      ['added later', 'last day', 'first day'],
    );
    expect(store.transactions(), hasLength(5));
    expect(store.transactionCounts(), {food.id: 5});
  });

  test('filters transactions and months by category', () {
    final food = addCategory('Food');
    final rent = addCategory('Rent');
    final salary = addCategory('Salary', TransactionType.income);
    addTransaction(food, DateTime.utc(2026, 10, 31), note: 'food');
    addTransaction(rent, DateTime.utc(2026, 12, 1), note: 'rent');
    addTransaction(salary, DateTime.utc(2026, 12, 2), note: 'salary');
    addTransaction(food, DateTime.utc(2027, 1, 1), note: 'food again');

    List<String?> notes(Set<Category> categories) => [
      for (final t in store.transactions(
        to: DateTime.utc(2026, 12, 31),
        categoryIds: {for (final c in categories) c.id},
      ))
        t.note,
    ];
    expect(notes({food}), ['food']);
    expect(notes({food, salary}), ['salary', 'food']);
    expect(notes({}), ['salary', 'rent', 'food']);

    final [january, december, october] = [
      DateTime.utc(2027),
      DateTime.utc(2026, 12),
      DateTime.utc(2026, 10),
    ];
    expect(store.months(), [january, december, october]);
    expect(store.months(categoryIds: {food.id}), [january, october]);
  });

  test('keeps category names unique per type, ignoring case', () {
    final food = addCategory('Food');
    addCategory('Food', TransactionType.income);

    expect(() => addCategory('FOOD'), throwsA(isA<StoreException>()));
    final renamed = store.saveCategory(
      const CategoryDraft(name: 'food', type: TransactionType.expense),
      id: food.id,
    );
    expect(renamed.id, food.id);
    expect(store.categories(), hasLength(2));
  });

  test("doesn't delete a category that has transactions", () {
    final food = addCategory('Food');
    final transaction = addTransaction(food, DateTime.utc(2026, 12, 1));

    expect(() => store.deleteCategory(food.id), throwsA(isA<StoreException>()));
    expect(store.categoryById(food.id), isNotNull);

    store.deleteTransaction(transaction.id);
    store.deleteCategory(food.id);
    expect(store.categories(), isEmpty);
  });

  test('an item changed again after it was sent stays pending', () {
    final food = addCategory('Food');
    final sent = store.pendingChanges().single;
    store.saveCategory(
      const CategoryDraft(name: 'Eating', type: TransactionType.expense),
      id: food.id,
    );

    store.markSent(sent);
    expect(store.pendingChanges().single.id, food.id);
    store.markSent(store.pendingChanges().single);
    expect(store.pendingChanges(), isEmpty);
  });

  test('two stores on one file see each other, and the data is kept', () {
    final other = LocalStore.open('${directory.path}/store.db');
    final food = addCategory('Food');
    expect(other.categories().single.id, food.id);
    other.saveTransaction(
      TransactionDraft(
        type: TransactionType.expense,
        amount: 2350,
        currency: 'PLN',
        categoryId: food.id,
        date: DateTime.utc(2026, 12, 30),
      ),
    );
    other.close();
    store.close();

    store = LocalStore.open('${directory.path}/store.db');
    expect(store.transactions().single.amount, 2350);
    expect(store.pendingChanges(), hasLength(2));
  });
}
