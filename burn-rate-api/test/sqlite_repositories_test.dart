import 'dart:io';

import 'package:burn_rate_api/burn_rate_api.dart';
import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  group('openDatabase', () {
    test('initializes schema, sets userVersion, and enables foreign keys', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);

      expect(db.userVersion, schemaVersion);
      final fk = db.select('PRAGMA foreign_keys');
      expect(fk.single.values.single, 1);

      final tables = db
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
          )
          .map((r) => r['name'] as String)
          .toList();
      expect(tables, containsAll(['categories', 'transactions']));
    });

    test(
      'persists data on disk across reopen and migration is idempotent',
      () async {
        final dir = await Directory.systemTemp.createTemp('burn_rate_db_test_');
        addTearDown(() => dir.delete(recursive: true));
        final dbPath = '${dir.path}/burn_rate.db';

        final db1 = openDatabase(dbPath);
        final categories1 = SqliteCategoryRepository(db1);
        final transactions1 = SqliteTransactionRepository(db1);

        final cat = await categories1.create(
          const CategoryInput(name: 'Groceries', type: TransactionType.expense),
        );
        final tx = await transactions1.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 4250,
            currency: 'PLN',
            categoryId: cat.id,
            date: DateTime.utc(2026, 11, 27),
            note: 'Market',
          ),
        );
        db1.close();

        final db2 = openDatabase(dbPath);
        addTearDown(db2.close);
        expect(db2.userVersion, schemaVersion);

        final categories2 = SqliteCategoryRepository(db2);
        final transactions2 = SqliteTransactionRepository(db2);

        final fetchedCat = await categories2.getById(cat.id);
        expect(fetchedCat, isNotNull);
        expect(fetchedCat!.name, 'Groceries');
        expect(fetchedCat.type, TransactionType.expense);

        final fetchedTx = await transactions2.getById(tx.id);
        expect(fetchedTx, isNotNull);
        expect(fetchedTx!.amount, 4250);
        expect(fetchedTx.currency, 'PLN');
        expect(fetchedTx.categoryId, cat.id);
        expect(fetchedTx.date, DateTime.utc(2026, 11, 27));
        expect(fetchedTx.note, 'Market');
      },
    );

    test(
      'step 2 renames existing duplicates and enforces unique names',
      () async {
        final dir = await Directory.systemTemp.createTemp('burn_rate_db_test_');
        addTearDown(() => dir.delete(recursive: true));
        final dbPath = '${dir.path}/burn_rate.db';

        final v1 = sqlite3.open(dbPath);
        v1.execute('''
        CREATE TABLE categories (
          id   TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          type TEXT NOT NULL CHECK (type IN ('expense', 'income'))
        ) STRICT;
        INSERT INTO categories VALUES
          ('aaaaaaaa-1', 'Food', 'expense'),
          ('bbbbbbbb-2', 'food', 'expense'),
          ('cccccccc-3', 'Food', 'expense'),
          ('dddddddd-4', 'Food', 'income');
        CREATE TABLE transactions (id TEXT PRIMARY KEY) STRICT;
        PRAGMA user_version = 1;
      ''');
        v1.close();

        final db = openDatabase(dbPath);
        addTearDown(db.close);

        expect(db.userVersion, schemaVersion);
        expect(
          [
            for (final row in db.select(
              'SELECT name FROM categories ORDER BY id',
            ))
              row['name'],
          ],
          ['Food', 'food (bbbbbbbb)', 'Food (cccccccc)', 'Food'],
        );
        expect(
          () => db.execute(
            "INSERT INTO categories VALUES ('e', 'FOOD', 'expense')",
          ),
          throwsA(isA<SqliteException>()),
        );
      },
    );

    test('every write raises the revision, and the id stays', () {
      final db = openDatabase(':memory:');
      addTearDown(db.close);

      final seen = [readSyncState(db)];
      for (final sql in [
        "INSERT INTO categories VALUES ('c', 'Food', 'expense')",
        "INSERT INTO transactions VALUES ('t', 'expense', 1, 'PLN', 'c', '2026-01-01', NULL)",
        "UPDATE transactions SET amount = 2",
        "UPDATE categories SET name = 'Eating'",
        "DELETE FROM transactions",
        "DELETE FROM categories",
      ]) {
        db.execute(sql);
        seen.add(readSyncState(db));
      }

      expect({for (final state in seen) state.databaseId}, hasLength(1));
      expect([for (final state in seen) state.revision], [1, 2, 3, 4, 5, 6, 7]);
    });
  });

  group('SqliteCategoryRepository', () {
    late Database db;
    late SqliteCategoryRepository categories;
    late SqliteTransactionRepository transactions;

    setUp(() {
      db = openDatabase(':memory:');
      categories = SqliteCategoryRepository(db);
      transactions = SqliteTransactionRepository(db);
    });

    tearDown(() => db.close());

    test('list returns empty initially, sorts case-insensitively ascending, and filters by type', () async {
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
    });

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

      // Replacing with identical values still reports the row as existing.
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

    test(
      'delete enforces ON DELETE RESTRICT when transactions reference category',
      () async {
        final cat = await categories.create(
          const CategoryInput(name: 'Rent', type: TransactionType.expense),
        );
        await transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 200000,
            currency: 'PLN',
            categoryId: cat.id,
            date: DateTime.utc(2026, 11, 1),
          ),
        );

        await expectLater(
          () => categories.delete(cat.id),
          throwsA(isA<SqliteException>()),
        );
      },
    );
  });

  group('SqliteTransactionRepository', () {
    late Database db;
    late SqliteCategoryRepository categories;
    late SqliteTransactionRepository transactions;

    setUp(() {
      db = openDatabase(':memory:');
      categories = SqliteCategoryRepository(db);
      transactions = SqliteTransactionRepository(db);
    });

    tearDown(() => db.close());

    test('create, getById, replace, and delete work end to end', () async {
      final food = await categories.create(
        const CategoryInput(name: 'Food', type: TransactionType.expense),
      );
      final refund = await categories.create(
        const CategoryInput(name: 'Refund', type: TransactionType.income),
      );

      final created = await transactions.create(
        TransactionInput(
          type: TransactionType.expense,
          amount: 1550,
          currency: 'PLN',
          categoryId: food.id,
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
      expect(fetched.categoryId, food.id);
      expect(fetched.date, DateTime.utc(2026, 11, 10));
      expect(fetched.note, 'Lunch');
      expect(await transactions.getById('missing'), isNull);

      final replaced = await transactions.replace(
        created.id,
        TransactionInput(
          type: TransactionType.income,
          amount: 1550,
          currency: 'EUR',
          categoryId: refund.id,
          date: DateTime.utc(2026, 11, 12),
          note: null,
        ),
      );
      expect(replaced, isNotNull);
      expect(replaced!.id, created.id);
      expect(replaced.type, TransactionType.income);
      expect(replaced.currency, 'EUR');
      expect(replaced.categoryId, refund.id);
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
            categoryId: food.id,
            date: DateTime.utc(2026, 11, 12),
          ),
        ),
        isNull,
      );

      expect(await transactions.delete(created.id), isTrue);
      expect(await transactions.getById(created.id), isNull);
      expect(await transactions.delete(created.id), isFalse);
    });

    test('create enforces foreign key constraint on category_id', () async {
      await expectLater(
        () => transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 500,
            currency: 'PLN',
            categoryId: 'non-existent-category',
            date: DateTime.utc(2026, 11, 27),
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'list sorts by date ascending and supports all filter combinations',
      () async {
        expect(await transactions.list(), isEmpty);

        final food = await categories.create(
          const CategoryInput(name: 'Food', type: TransactionType.expense),
        );
        final rent = await categories.create(
          const CategoryInput(name: 'Rent', type: TransactionType.expense),
        );
        final salary = await categories.create(
          const CategoryInput(name: 'Salary', type: TransactionType.income),
        );

        final t3 = await transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 300,
            currency: 'PLN',
            categoryId: food.id,
            date: DateTime.utc(2026, 11, 20),
          ),
        );
        final t1 = await transactions.create(
          TransactionInput(
            type: TransactionType.income,
            amount: 500000,
            currency: 'PLN',
            categoryId: salary.id,
            date: DateTime.utc(2026, 11, 1),
          ),
        );
        final t2 = await transactions.create(
          TransactionInput(
            type: TransactionType.expense,
            amount: 200000,
            currency: 'PLN',
            categoryId: rent.id,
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
          (await transactions.list(type: TransactionType.expense))
              .map((t) => t.id),
          [t2.id, t3.id],
        );
        expect(
          (await transactions.list(categoryId: food.id)).map((t) => t.id),
          [t3.id],
        );
        expect(
          (await transactions.list(
            from: DateTime.utc(2026, 11, 5),
            to: DateTime.utc(2026, 11, 25),
            type: TransactionType.expense,
            categoryId: rent.id,
          )).map((t) => t.id),
          [t2.id],
        );
      },
    );

    test('existsWithCategory reflects current transactions', () async {
      final cat = await categories.create(
        const CategoryInput(name: 'Coffee', type: TransactionType.expense),
      );
      expect(await transactions.existsWithCategory(cat.id), isFalse);

      final tx = await transactions.create(
        TransactionInput(
          type: TransactionType.expense,
          amount: 1800,
          currency: 'PLN',
          categoryId: cat.id,
          date: DateTime.utc(2026, 11, 27),
        ),
      );
      expect(await transactions.existsWithCategory(cat.id), isTrue);

      await transactions.delete(tx.id);
      expect(await transactions.existsWithCategory(cat.id), isFalse);
    });
  });
}
