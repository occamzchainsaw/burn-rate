import 'dart:io';

import 'package:burn_rate_core/burn_rate_core.dart';

/// Demonstrates `burn_rate_core` money formatting, summaries, and API client.
///
/// To run against a live `burn-rate-api` server:
///   BURN_RATE_API_KEY=dev-key-not-secret-0000000000000 dart run ../burn-rate-api/bin/server.dart
///   BURN_RATE_API_KEY=dev-key-not-secret-0000000000000 dart run example/burn_rate_core_example.dart
Future<void> main() async {
  final money = MoneyFormat(locale: 'pl_PL', currencyName: 'PLN');

  // 1. Parse user input into minor units (grosze) and format it back.
  final groceriesAmount = money.parse('45,99')!;
  final coffeeAmount = money.parse('18.50')!;
  print('Parsed amounts: $groceriesAmount, $coffeeAmount minor units');
  print(
    'Formatted: ${money.format(groceriesAmount)}, ${money.format(coffeeAmount)}',
  );

  // 2. Talk to a running Burn Rate API instance.
  final baseUrl = Uri.parse(
    Platform.environment['BURN_RATE_API_URL'] ?? 'http://localhost:8080',
  );
  final apiKey =
      Platform.environment['BURN_RATE_API_KEY'] ??
      'dev-key-not-secret-0000000000000';

  final client = BurnRateClient(baseUrl, apiKey: apiKey);

  try {
    final groceries = await client.categories.create(
      const CategoryDraft(name: 'Groceries', type: TransactionType.expense),
    );
    final cafes = await client.categories.create(
      const CategoryDraft(name: 'Cafes', type: TransactionType.expense),
    );

    final tx1 = await client.transactions.create(
      TransactionDraft(
        type: TransactionType.expense,
        amount: groceriesAmount,
        currency: money.currencyName,
        categoryId: groceries.id,
        date: DateTime(2026, 11, 18),
        note: 'Weekly groceries',
      ),
    );
    final tx2 = await client.transactions.create(
      TransactionDraft(
        type: TransactionType.expense,
        amount: coffeeAmount,
        currency: money.currencyName,
        categoryId: cafes.id,
        date: DateTime(2026, 11, 20),
        note: 'Flat white',
      ),
    );

    final expenses = await client.transactions.list(
      type: TransactionType.expense,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );

    final categoryNames = {groceries.id: groceries.name, cafes.id: cafes.name};
    print('\nNovember expenses:');
    for (final total in totalsByCategory(expenses)) {
      final name = categoryNames[total.categoryId] ?? total.categoryId;
      print('  $name: ${money.format(total.total)}');
    }

    // Clean up created demo records.
    await client.transactions.delete(tx1.id);
    await client.transactions.delete(tx2.id);
    await client.categories.delete(groceries.id);
    await client.categories.delete(cafes.id);
  } on ApiConnectionException catch (e) {
    print('\nCould not reach API at $baseUrl (${e.message}).');
    print(
      'Start burn-rate-api first to run the live API portion of this example.',
    );
  } on ApiException catch (e) {
    print('\nAPI returned ${e.statusCode}: ${e.message}');
  } finally {
    client.close();
  }
}
