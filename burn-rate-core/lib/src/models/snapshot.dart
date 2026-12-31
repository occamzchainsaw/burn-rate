import 'category.dart';
import 'transaction.dart';

/// The same version always stands for the same data.
class DatabaseVersion {
  const DatabaseVersion(this.databaseId, this.revision);

  final String databaseId;

  /// Goes up with every change
  final int revision;

  @override
  String toString() => '$databaseId.$revision';
}

/// Everything the server has at one moment
class Snapshot {
  const Snapshot({
    required this.version,
    required this.categories,
    required this.transactions,
  });

  final DatabaseVersion version;
  final List<Category> categories;
  final List<Transaction> transactions;

  factory Snapshot.fromJson(Map<String, Object?> json) => Snapshot(
    version: DatabaseVersion(
      json['databaseId'] as String,
      json['revision'] as int,
    ),
    categories: [
      for (final item in json['categories'] as List)
        Category.fromJson(item as Map<String, dynamic>),
    ],
    transactions: [
      for (final item in json['transactions'] as List)
        Transaction.fromJson(item as Map<String, dynamic>),
    ],
  );
}
