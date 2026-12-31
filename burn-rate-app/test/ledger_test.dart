import 'dart:async';

import 'package:burn_rate_app/src/ledger.dart';
import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_server.dart';

void main() {
  test('loads one month, newest first', () async {
    final client = FakeServer().connect(testConnection);
    final food = await client.categories.create(
      const CategoryDraft(name: 'Food', type: TransactionType.expense),
    );
    for (final date in [
      '2026-10-31',
      '2026-11-01',
      '2026-11-30',
      '2026-12-01',
    ]) {
      await client.transactions.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: 100,
          currency: 'PLN',
          categoryId: food.id,
          date: parseDate(date),
        ),
      );
    }

    final ledger = Ledger(client, month: DateTime(2026, 11, 22));
    addTearDown(ledger.dispose);
    await ledger.load();

    expect(
      [for (final t in ledger.transactions) formatDate(t.date)],
      ['2026-11-30', '2026-11-01'],
    );
    expect(ledger.categoryById(food.id)!.name, 'Food');
  });

  test('a slow response for an earlier month is dropped', () async {
    final november = Completer<void>();
    final client = BurnRateClient(
      Uri.parse('https://server.test'),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/categories')) {
          return http.Response('[]', 200);
        }
        final from = request.url.queryParameters['from']!;
        if (from == '2026-11-01') await november.future;
        return http.Response(
          '[{"id":"$from","type":"expense","amount":1,"currency":"PLN",'
          '"categoryId":"c","date":"$from","note":null}]',
          200,
        );
      }),
    );
    final ledger = Ledger(client, month: DateTime(2026, 11));
    addTearDown(ledger.dispose);

    final slow = ledger.load();
    await ledger.showMonth(DateTime(2026, 12));
    november.complete();
    await slow;

    expect(ledger.transactions.single.id, '2026-12-01');
    expect(ledger.isLoading, isFalse);
  });
}
