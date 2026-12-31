import 'package:burn_rate_shared/burn_rate_shared.dart';

import '../models/transaction.dart';

// Storage abstraction
abstract interface class TransactionRepository {
  Future<List<Transaction>> list({
    DateTime? from,
    DateTime? to,
    TransactionType? type,
    String? categoryId,
  });

  Future<Transaction?> getById(String id);

  /// Makes up an id unless given one
  Future<Transaction> create(TransactionInput input, {String? id});

  /// Returns null if [id] doesn't exist
  Future<Transaction?> replace(String id, TransactionInput input);

  /// Returns false if [id] doesn't exist
  Future<bool> delete(String id);

  Future<bool> existsWithCategory(String categoryId);
}
