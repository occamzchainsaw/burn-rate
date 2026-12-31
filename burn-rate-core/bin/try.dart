import 'package:burn_rate_core/burn_rate_core.dart';

Future<void> main() async {
  const devKey = 'dev-key-not-secret-0000000000000';
  final client = BurnRateClient(
    Uri.parse('http://localhost:8080'),
    apiKey: devKey,
  );

  try {
    final groceries = await client.categories.create(
      const CategoryDraft(name: 'Groceries', type: TransactionType.expense),
    );
    print('created category: ${groceries.id} ${groceries.name}');

    final t1 = await client.transactions.create(
      TransactionDraft(
        type: TransactionType.expense,
        amount: 4599,
        currency: 'PLN',
        categoryId: groceries.id,
        date: DateTime(2026, 11, 18),
        note: 'Biedronka',
      ),
    );
    final t2 = await client.transactions.create(
      TransactionDraft(
        type: TransactionType.expense,
        amount: 1250,
        currency: 'PLN',
        categoryId: groceries.id,
        date: DateTime(2026, 11, 20),
      ),
    );
    print('created transactions: ${t1.id}, ${t2.id}');

    final fetched = await client.categories.getById(groceries.id);
    print('get category: ${fetched.name} (${fetched.type.name})');

    final fetchedTx = await client.transactions.getById(t1.id);
    print(
      'get transaction: ${fetchedTx.amount} ${fetchedTx.currency} ${formatDate(fetchedTx.date)} ${fetchedTx.note}',
    );

    print('all transactions in category:');
    for (final t in await client.transactions.list(categoryId: groceries.id)) {
      print('  ${formatDate(t.date)}  ${t.amount}  ${t.note ?? '-'}');
    }

    print('from 2026-11-19:');
    for (final t in await client.transactions.list(
      from: DateTime(2026, 11, 19),
    )) {
      print('  ${formatDate(t.date)}  ${t.amount}');
    }

    await client.transactions.delete(t1.id);
    await client.transactions.delete(t2.id);
    await client.categories.delete(groceries.id);
    print('deleted them again');
  } on ApiConnectionException catch (e) {
    print('connection failed: ${e.message}');
  } on ApiException catch (e) {
    print('server error ${e.statusCode}: ${e.message}');
  } finally {
    client.close();
  }
}
