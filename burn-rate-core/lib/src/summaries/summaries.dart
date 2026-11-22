import '../models/transaction.dart';

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.total);

  final String categoryId;
  final int total;
}

List<CategoryTotal> totalsByCategory(Iterable<Transaction> transactions) {
  final Map<String, int> aggregated = transactions.fold({}, (map, transaction) {
    final currentTotal = map[transaction.categoryId] ?? 0;
    map[transaction.categoryId] = currentTotal + transaction.amount;
    return map;
  });

  return aggregated.entries
      .map((entry) => CategoryTotal(entry.key, entry.value))
      .toList();
}

CategoryTotal totalForCategory(
  Iterable<Transaction> transactions,
  String categoryId,
) {
  final filtered = transactions.where((e) => e.categoryId == categoryId);
  final total = filtered.fold<int>(
    0,
    (current, transaction) => current + transaction.amount,
  );
  return CategoryTotal(categoryId, total);
}
