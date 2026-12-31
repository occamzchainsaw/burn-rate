import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:test/test.dart';

String _normalizeSpaces(String value) =>
    value.replaceAll(RegExp(r'[\u00A0\u202F]'), ' ');

Transaction _tx({
  String id = 'tx-1',
  TransactionType type = TransactionType.expense,
  int amount = 1000,
  String currency = 'PLN',
  String categoryId = 'cat-1',
  DateTime? date,
  String? note,
}) => Transaction(
  id: id,
  type: type,
  amount: amount,
  currency: currency,
  categoryId: categoryId,
  date: date ?? DateTime.utc(2026, 11, 22),
  note: note,
);

void main() {
  group('models', () {
    test('CategoryDraft.toJson serializes name and type', () {
      const draft = CategoryDraft(
        name: 'Groceries',
        type: TransactionType.expense,
      );
      expect(draft.toJson(), {'name': 'Groceries', 'type': 'expense'});
    });

    test('Category.fromJson parses valid JSON and rejects invalid type', () {
      final category = Category.fromJson({
        'id': 'c-1',
        'name': 'Salary',
        'type': 'income',
      });
      expect(category.id, 'c-1');
      expect(category.name, 'Salary');
      expect(category.type, TransactionType.income);

      expect(
        () =>
            Category.fromJson({'id': 'c-2', 'name': 'Bad', 'type': 'transfer'}),
        throwsFormatException,
      );
    });

    test('TransactionDraft.toJson formats date as YYYY-MM-DD', () {
      final draft = TransactionDraft(
        type: TransactionType.expense,
        amount: 4599,
        currency: 'PLN',
        categoryId: 'cat-1',
        date: DateTime(2026, 1, 5),
        note: 'Biedronka',
      );
      expect(draft.toJson(), {
        'type': 'expense',
        'amount': 4599,
        'currency': 'PLN',
        'categoryId': 'cat-1',
        'date': '2026-01-05',
        'note': 'Biedronka',
      });

      final withoutNote = TransactionDraft(
        type: TransactionType.income,
        amount: 10000,
        currency: 'EUR',
        categoryId: 'cat-2',
        date: DateTime.utc(2026, 11, 22),
      );
      expect(withoutNote.toJson()['note'], isNull);
    });

    test('Transaction.fromJson parses valid JSON and validates fields', () {
      final tx = Transaction.fromJson({
        'id': 't-1',
        'type': 'expense',
        'amount': 1250,
        'currency': 'PLN',
        'categoryId': 'cat-1',
        'date': '2026-11-20',
        'note': 'Coffee',
      });
      expect(tx.id, 't-1');
      expect(tx.type, TransactionType.expense);
      expect(tx.amount, 1250);
      expect(tx.currency, 'PLN');
      expect(tx.categoryId, 'cat-1');
      expect(tx.date, DateTime.utc(2026, 11, 20));
      expect(tx.note, 'Coffee');

      final noNote = Transaction.fromJson({
        'id': 't-2',
        'type': 'income',
        'amount': 500,
        'currency': 'USD',
        'categoryId': 'cat-2',
        'date': '2026-11-21',
        'note': null,
      });
      expect(noNote.note, isNull);

      expect(
        () => Transaction.fromJson({
          'id': 't-3',
          'type': 'expense',
          'amount': 500,
          'currency': 'PLN',
          'categoryId': 'cat-1',
          'date': '2026-02-30',
        }),
        throwsFormatException,
      );
    });

    test('exceptions expose fields and readable toString', () {
      const apiErr = ApiException(409, 'Conflict');
      expect(apiErr.statusCode, 409);
      expect(apiErr.message, 'Conflict');
      expect(apiErr.toString(), 'ApiException(409): Conflict');

      const connErr = ApiConnectionException('Timed out');
      expect(connErr.message, 'Timed out');
      expect(connErr.toString(), 'ApiConnectionException: Timed out');
    });
  });

  group('MoneyFormat', () {
    test('formats minor units using default pl_PL / PLN settings', () {
      final fmt = MoneyFormat();
      expect(_normalizeSpaces(fmt.format(0)), '0,00 zł');
      expect(_normalizeSpaces(fmt.format(5)), '0,05 zł');
      expect(_normalizeSpaces(fmt.format(4599)), '45,99 zł');
      expect(_normalizeSpaces(fmt.format(123456)), '1 234,56 zł');
      expect(_normalizeSpaces(fmt.format(-2550)), '-25,50 zł');
    });

    test('formats minor units for other locales and currencies', () {
      final usd = MoneyFormat(locale: 'en_US', currencyName: 'USD');
      expect(usd.format(123456), r'$1,234.56');
      expect(usd.format(99), r'$0.99');

      final eur = MoneyFormat(locale: 'de_DE', currencyName: 'EUR');
      expect(_normalizeSpaces(eur.format(4599)), '45,99 €');
    });

    test('parses valid decimal inputs into minor units', () {
      final fmt = MoneyFormat();
      expect(fmt.parse('0'), 0);
      expect(fmt.parse('0.00'), 0);
      expect(fmt.parse('0.05'), 5);
      expect(fmt.parse('45'), 4500);
      expect(fmt.parse('45.5'), 4550);
      expect(fmt.parse('45,5'), 4550);
      expect(fmt.parse('45.99'), 4599);
      expect(fmt.parse('45,99'), 4599);
      expect(fmt.parse(' 1 234,50 '), 123450);
    });

    test('uses the number of decimals the currency has', () {
      final jpy = MoneyFormat(locale: 'en_US', currencyName: 'JPY');
      expect(jpy.format(4599), '¥4,599');
      expect(jpy.formatPlain(4599), '4599');
      expect(jpy.parse('4599'), 4599);
      expect(jpy.parse('45.5'), isNull);

      final kwd = MoneyFormat(locale: 'en_US', currencyName: 'KWD');
      expect(kwd.parse('1.5'), 1500);
      expect(kwd.formatPlain(1005), '1.005');
    });

    test('formatPlain round-trips through parse', () {
      final fmt = MoneyFormat();
      expect(fmt.formatPlain(123456), '1234,56');
      for (final amount in [0, 5, 50, 100, 4599, 123456789]) {
        expect(fmt.parse(fmt.formatPlain(amount)), amount);
      }
    });

    test('returns null for invalid amount strings', () {
      final fmt = MoneyFormat();
      for (final invalid in [
        '',
        '   ',
        'abc',
        '-10.00',
        '12.345',
        '12.',
        '.50',
        '12,34,56',
        '45.99 zł',
        '9' * 13,
      ]) {
        expect(fmt.parse(invalid), isNull, reason: 'Input: "$invalid"');
      }
    });
  });

  group('summaries', () {
    test('totalsByCategory returns empty list for empty iterable', () {
      expect(totalsByCategory(const []), isEmpty);
    });

    test('totalsByCategory adds up per category and currency', () {
      final totals = totalsByCategory([
        _tx(id: '1', categoryId: 'food', amount: 1500),
        _tx(id: '2', categoryId: 'rent', amount: 200000),
        _tx(id: '3', categoryId: 'food', amount: 2550),
        _tx(id: '4', categoryId: 'food', amount: 700, currency: 'EUR'),
      ]);

      expect(
        [for (final t in totals) (t.categoryId, t.currency, t.total)],
        [('food', 'EUR', 700), ('rent', 'PLN', 200000), ('food', 'PLN', 4050)],
      );
    });

    test('totalForCategory sums one currency or returns 0', () {
      final transactions = [
        _tx(id: '1', categoryId: 'food', amount: 1200),
        _tx(id: '2', categoryId: 'rent', amount: 50000),
        _tx(id: '3', categoryId: 'food', amount: 850),
        _tx(id: '4', categoryId: 'food', amount: 99, currency: 'EUR'),
      ];

      final food = totalForCategory(transactions, 'food', 'PLN');
      expect(
        (food.categoryId, food.currency, food.total),
        ('food', 'PLN', 2050),
      );
      expect(totalForCategory(transactions, 'travel', 'PLN').total, 0);
    });

    test('monthlySummaries returns empty list for empty iterable', () {
      expect(monthlySummaries(const []), isEmpty);
    });

    test('monthlySummaries splits by month and currency', () {
      const income = TransactionType.income;
      final summaries = monthlySummaries([
        _tx(id: '1', amount: 3000, date: DateTime.utc(2026, 12, 1)),
        _tx(id: '2', amount: 1000, date: DateTime.utc(2026, 11, 30)),
        _tx(id: '3', amount: 500, date: DateTime.utc(2026, 11, 1)),
        _tx(
          id: '4',
          amount: 9000,
          date: DateTime.utc(2026, 11, 10),
          type: income,
        ),
        _tx(
          id: '5',
          amount: 250,
          date: DateTime.utc(2026, 11, 5),
          currency: 'EUR',
        ),
        _tx(id: '6', amount: 100, date: DateTime.utc(2025, 11, 5)),
      ]);

      expect(
        [
          for (final s in summaries)
            (formatDate(s.month), s.currency, s.spent, s.earned, s.difference),
        ],
        [
          ('2025-11-01', 'PLN', 100, 0, -100),
          ('2026-11-01', 'EUR', 250, 0, -250),
          ('2026-11-01', 'PLN', 1500, 9000, 7500),
          ('2026-12-01', 'PLN', 3000, 0, -3000),
        ],
      );
    });
  });
}
