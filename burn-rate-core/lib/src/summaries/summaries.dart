import 'package:burn_rate_shared/burn_rate_shared.dart';

import '../models/transaction.dart';

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.currency, this.total);

  final String categoryId;
  final String currency;

  /// Minor units of [currency]
  final int total;
}

class MonthSummary {
  const MonthSummary({
    required this.month,
    required this.currency,
    required this.spent,
    required this.earned,
  });

  /// First day of the month, UTC
  final DateTime month;
  final String currency;

  /// Minor units of [currency]
  final int spent;

  /// Minor units of [currency]
  final int earned;

  /// Negative when more was spent than earned
  int get difference => earned - spent;
}

/// One total per category and currency, largest first within each currency.
/// Amounts in different currencies are never added together.
List<CategoryTotal> totalsByCategory(Iterable<Transaction> transactions) {
  final totals = <(String categoryId, String currency), int>{};
  for (final t in transactions) {
    final key = (t.categoryId, t.currency);
    totals[key] = (totals[key] ?? 0) + t.amount;
  }

  return [
    for (final MapEntry(key: (categoryId, currency), value: total)
        in totals.entries)
      CategoryTotal(categoryId, currency, total),
  ]..sort((a, b) {
    final byCurrency = a.currency.compareTo(b.currency);
    return byCurrency != 0 ? byCurrency : b.total.compareTo(a.total);
  });
}

/// The total of one category in one currency, 0 if it has no transactions.
CategoryTotal totalForCategory(
  Iterable<Transaction> transactions,
  String categoryId,
  String currency,
) {
  final total = transactions
      .where((t) => t.categoryId == categoryId && t.currency == currency)
      .fold(0, (sum, t) => sum + t.amount);
  return CategoryTotal(categoryId, currency, total);
}

/// One summary per month and currency that has transactions, oldest month
/// first, then by currency code.
List<MonthSummary> monthlySummaries(Iterable<Transaction> transactions) {
  final sums = <(DateTime month, String currency), (int spent, int earned)>{};
  for (final t in transactions) {
    final key = (DateTime.utc(t.date.year, t.date.month), t.currency);
    final (spent, earned) = sums[key] ?? (0, 0);
    sums[key] = switch (t.type) {
      TransactionType.expense => (spent + t.amount, earned),
      TransactionType.income => (spent, earned + t.amount),
    };
  }

  return [
    for (final MapEntry(key: (month, currency), value: (spent, earned))
        in sums.entries)
      MonthSummary(
        month: month,
        currency: currency,
        spent: spent,
        earned: earned,
      ),
  ]..sort((a, b) {
    final byMonth = a.month.compareTo(b.month);
    return byMonth != 0 ? byMonth : a.currency.compareTo(b.currency);
  });
}
