import 'package:burn_rate_api/burn_rate_api.dart';
import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:test/test.dart';

void main() {
  group('InMemoryCategoryRepository', () {
    late InMemoryCategoryRepository categories;

    setUp(() {
      categories = InMemoryCategoryRepository();
    });

    test(
      'list returns empty initially, sorts case-insensitively ascending, and filters by type',
      () async {
        expect(await categories.list(), isEmpty);

        final zeta = await categories.create(
          const CategoryInput(name: 'Zeta', type: TransactionType.expense),
        );
        final alpha = await categories.create(
          const CategoryInput(name: 'alpha', type: TransactionType.expense),
        );
        final beta = await categories.create(
          const CategoryInput(name: 'Beta', type: TransactionType.income),
        );

        final all = await categories.list();
        expect(all.map((c) => c.id), [alpha.id, beta.id, zeta.id]);

        final expenses = await categories.list(type: TransactionType.expense);
        expect(expenses.map((c) => c.id), [alpha.id, zeta.id]);

        final incomes = await categories.list(type: TransactionType.income);
        expect(incomes.map((c) => c.id), [beta.id]);
      },
    );

    test('create, getById, replace, and delete work end to end', () async {
      final created = await categories.create(
        const CategoryInput(name: 'Food', type: TransactionType.expense),
      );
      expect(created.id, isNotEmpty);

      final fetched = await categories.getById(created.id);
      expect(fetched, isNotNull);
      expect(fetched!.name, 'Food');
      expect(fetched.type, TransactionType.expense);
      expect(await categories.getById('missing'), isNull);

      final replaced = await categories.replace(
        created.id,
        const CategoryInput(name: 'Bonus', type: TransactionType.income),
      );
      expect(replaced, isNotNull);
      expect(replaced!.id, created.id);
      expect(replaced.name, 'Bonus');
      expect(replaced.type, TransactionType.income);

      final sameValues = await categories.replace(
        created.id,
        const CategoryInput(name: 'Bonus', type: TransactionType.income),
      );
      expect(sameValues, isNotNull);

      expect(
        await categories.replace(
          'missing',
          const CategoryInput(name: 'Other', type: TransactionType.expense),
        ),
        isNull,
      );

      expect(await categories.delete(created.id), isTrue);
      expect(await categories.getById(created.id), isNull);
      expect(await categories.delete(created.id), isFalse);
    });
  });

  group('InMemoryTransactionRepository', () {
    late InMemoryTransactionRepository transactions;

    setUp(() {
      transactions = InMemoryTransactionRepository();
    });

    test('create, getById, replace, and delete work end to end', () async {
      final created = await transactions.create(
        TransactionInput(
          type: TransactionType.expense,
          amount: 1550,
          currency: 'PLN',
          categoryId: 'cat-food',
          date: DateTime.utc(2026, 11, 10),
          note: 'Lunch',
        ),
      );
      expect(created.id, isNotEmpty);

      final fetched = await transactions.getById(created.id);
      expect(fetched, isNotNull);
      expect(fetched!.type, TransactionType.expense);
      expect(fetched.amount, 1550);
      expect(fetched.currency, 'PLN');
      expect(fetched.categoryId, 'cat-food');
      expect(fetched.date, DateTime.utc(2026, 11, 10));
      expect(fetched.note, 'Lunch');
      expect(await transactions.getById('missing'), isNull);

      final replaced = await transactions.replace(
        created.id,
        TransactionInput(
          type: TransactionType.income,
          amount: 1550,
          currency: 'EUR',
          categoryId: 'cat-refund',
          date: DateTime.utc(2026, 11, 12),
          note: null,
        ),
      );
      expect(replaced, isNotNull);
      expect(replaced!.id, created.id);
      expect(replaced.type, TransactionType.income);
      expect(replaced.currency, 'EUR');
      expect(replaced.categoryId, 'cat-refund');
      expect(replaced.date, DateTime.utc(2026, 11, 12));
      expect(replaced.note, isNull);

      final afterReplace = await transactions.getById(created.id);
      expect(afterReplace!.currency, 'EUR');
      expect(afterReplace.note, isNull);
      expect(afterReplace.date, DateTime.utc(2026, 11, 12));

      expect(
        await transactions.replace(
          'missing',
          TransactionInput(
            type: TransactionType.expense,
            amount: 100,
            currency: 'PLN',
            categoryId: 'cat-food',
            date: DateTime.utc(2026, 11, 12),
          ),
        ),
        isNull,
      );

      expect(await transactions.delete(created.id), isTrue);
      expect(await transactions.getById(created.id), isNull);
      expect(await transactions.delete(created.id), isFalse);
    });

    test(
      'list sorts by date ascending and supports all filter combinations',
      () async {
        expect(await transactions.list(), isEmpty);

        final t3 = await transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 300,
            currency: 'PLN',
            categoryId: 'cat-food',
            date: DateTime.utc(2026, 11, 20),
          ),
        );
        final t1 = await transactions.create(
          TransactionInput(
            type: TransactionType.income,
            amount: 500000,
            currency: 'PLN',
            categoryId: 'cat-salary',
            date: DateTime.utc(2026, 11, 1),
          ),
        );
        final t2 = await transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 200000,
            currency: 'PLN',
            categoryId: 'cat-rent',
            date: DateTime.utc(2026, 11, 10),
          ),
        );

        expect((await transactions.list()).map((t) => t.id), [
          t1.id,
          t2.id,
          t3.id,
        ]);
        expect(
          (await transactions.list(
            from: DateTime.utc(2026, 11, 1),
            to: DateTime.utc(2026, 11, 10),
          )).map((t) => t.id),
          [t1.id, t2.id],
        );
        expect(
          (await transactions.list(
            type: TransactionType.expense,
          )).map((t) => t.id),
          [t2.id, t3.id],
        );
        expect(
          (await transactions.list(categoryId: 'cat-food')).map((t) => t.id),
          [t3.id],
        );
        expect(
          (await transactions.list(
            from: DateTime.utc(2026, 11, 5),
            to: DateTime.utc(2026, 11, 25),
            type: TransactionType.expense,
            categoryId: 'cat-rent',
          )).map((t) => t.id),
          [t2.id],
        );
      },
    );

    test('existsWithCategory reflects current transactions', () async {
      expect(await transactions.existsWithCategory('cat-coffee'), isFalse);

      final tx = await transactions.create(
        TransactionInput(
          type: TransactionType.expense,
          amount: 1800,
          currency: 'PLN',
          categoryId: 'cat-coffee',
          date: DateTime.utc(2026, 11, 27),
        ),
      );
      expect(await transactions.existsWithCategory('cat-coffee'), isTrue);

      await transactions.delete(tx.id);
      expect(await transactions.existsWithCategory('cat-coffee'), isFalse);
    });
  });
}
