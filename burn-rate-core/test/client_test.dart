import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

http.Response _response(
  String body,
  int status, {
  Map<String, String> headers = const {},
  String? reasonPhrase,
  int version = apiVersion,
}) => http.Response(
  body,
  status,
  headers: {apiVersionHeader: '$version', ...headers},
  reasonPhrase: reasonPhrase,
);

void main() {
  final baseUrl = Uri.parse('http://localhost:8080');
  const apiKey = 'test-api-key-0123456789012345678';

  group('BurnRateClient HTTP behavior (MockClient)', () {
    test('sends Bearer authorization on GET, POST, PUT, and DELETE', () async {
      final seenAuth = <String, String?>{};
      final seenContentTypes = <String, String?>{};

      final mock = MockClient((request) async {
        seenAuth[request.method] = request.headers['authorization'];
        seenContentTypes[request.method] = request.headers['content-type'];

        if (request.method == 'GET') {
          return _response(jsonEncode([]), 200);
        }
        if (request.method == 'POST' || request.method == 'PUT') {
          return _response(
            jsonEncode({'id': 'c-1', 'name': 'Food', 'type': 'expense'}),
            request.method == 'POST' ? 201 : 200,
          );
        }
        if (request.method == 'DELETE') {
          return _response('', 204);
        }
        return _response('unexpected', 500);
      });

      final client = BurnRateClient(baseUrl, httpClient: mock, apiKey: apiKey);
      addTearDown(client.close);

      await client.categories.list();
      await client.categories.create(
        const CategoryDraft(name: 'Food', type: TransactionType.expense),
      );
      await client.categories.put(
        'c-1',
        const CategoryDraft(name: 'Food', type: TransactionType.expense),
      );
      await client.categories.delete('c-1');

      for (final method in ['GET', 'POST', 'PUT', 'DELETE']) {
        expect(seenAuth[method], 'Bearer $apiKey', reason: 'Method: $method');
      }
      expect(seenContentTypes['GET'], isNull);
      expect(seenContentTypes['DELETE'], isNull);
      expect(seenContentTypes['POST'], startsWith('application/json'));
      expect(seenContentTypes['PUT'], startsWith('application/json'));
    });

    test('omits authorization header when apiKey is empty', () async {
      late http.Request captured;
      final mock = MockClient((request) async {
        captured = request;
        return _response(jsonEncode([]), 200);
      });

      final client = BurnRateClient(baseUrl, httpClient: mock);
      addTearDown(client.close);

      await client.categories.list();
      expect(captured.headers.containsKey('authorization'), isFalse);
      expect(captured.url.hasQuery, isFalse);
    });

    test(
      'CategoriesClient builds expected paths, queries, and bodies',
      () async {
        final calls = <(String, Uri, String)>[];

        final mock = MockClient((request) async {
          calls.add((request.method, request.url, request.body));
          switch ((request.method, request.url.path)) {
            case ('GET', '/api/v1/categories'):
              return _response(
                jsonEncode([
                  {'id': 'c-1', 'name': 'Salary', 'type': 'income'},
                ]),
                200,
              );
            case ('GET', '/api/v1/categories/c-1'):
              return _response(
                jsonEncode({'id': 'c-1', 'name': 'Salary', 'type': 'income'}),
                200,
              );
            case ('POST', '/api/v1/categories'):
              return _response(
                jsonEncode({'id': 'c-2', 'name': 'Food', 'type': 'expense'}),
                201,
              );
            case ('PUT', '/api/v1/categories/c-2'):
              return _response(
                jsonEncode({'id': 'c-2', 'name': 'Dining', 'type': 'expense'}),
                200,
              );
            case ('DELETE', '/api/v1/categories/c-2'):
              return _response('', 204);
            default:
              return _response('not found', 404);
          }
        });

        final client = BurnRateClient(
          baseUrl,
          httpClient: mock,
          apiKey: apiKey,
        );
        addTearDown(client.close);

        final listed = await client.categories.list(
          type: TransactionType.income,
        );
        expect(listed, hasLength(1));
        expect(listed.single.name, 'Salary');

        final fetched = await client.categories.getById('c-1');
        expect(fetched.id, 'c-1');

        final created = await client.categories.create(
          const CategoryDraft(name: 'Food', type: TransactionType.expense),
        );
        expect(created.id, 'c-2');

        final replaced = await client.categories.put(
          'c-2',
          const CategoryDraft(name: 'Dining', type: TransactionType.expense),
        );
        expect(replaced.name, 'Dining');

        await client.categories.delete('c-2');

        expect(calls[0].$1, 'GET');
        expect(calls[0].$2.path, '/api/v1/categories');
        expect(calls[0].$2.queryParameters, {'type': 'income'});

        expect(calls[1].$1, 'GET');
        expect(calls[1].$2.path, '/api/v1/categories/c-1');

        expect(calls[2].$1, 'POST');
        expect(jsonDecode(calls[2].$3), {'name': 'Food', 'type': 'expense'});

        expect(calls[3].$1, 'PUT');
        expect(calls[3].$2.path, '/api/v1/categories/c-2');
        expect(jsonDecode(calls[3].$3), {'name': 'Dining', 'type': 'expense'});

        expect(calls[4].$1, 'DELETE');
        expect(calls[4].$2.path, '/api/v1/categories/c-2');
      },
    );

    test('TransactionsClient formats filter query params and bodies', () async {
      final calls = <(String, Uri, String)>[];
      final sampleTx = {
        'id': 't-1',
        'type': 'expense',
        'amount': 4599,
        'currency': 'PLN',
        'categoryId': 'c-1',
        'date': '2026-11-18',
        'note': 'Biedronka',
      };

      final mock = MockClient((request) async {
        calls.add((request.method, request.url, request.body));
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/transactions') {
          return _response(jsonEncode([sampleTx]), 200);
        }
        if (request.method == 'DELETE') {
          return _response('', 204);
        }
        return _response(
          jsonEncode(sampleTx),
          request.method == 'POST' ? 201 : 200,
        );
      });

      final client = BurnRateClient(baseUrl, httpClient: mock, apiKey: apiKey);
      addTearDown(client.close);

      final items = await client.transactions.list(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 30),
        type: TransactionType.expense,
        categoryId: 'c-1',
      );
      expect(items, hasLength(1));
      expect(items.single.date, DateTime.utc(2026, 11, 18));

      final draft = TransactionDraft(
        type: TransactionType.expense,
        amount: 4599,
        currency: 'PLN',
        categoryId: 'c-1',
        date: DateTime(2026, 11, 18),
        note: 'Biedronka',
      );
      await client.transactions.create(draft);
      await client.transactions.getById('t-1');
      await client.transactions.put('t-1', draft);
      await client.transactions.delete('t-1');

      expect(calls[0].$2.queryParameters, {
        'from': '2026-11-01',
        'to': '2026-11-30',
        'type': 'expense',
        'categoryId': 'c-1',
      });
      expect(jsonDecode(calls[1].$3), {
        'type': 'expense',
        'amount': 4599,
        'currency': 'PLN',
        'categoryId': 'c-1',
        'date': '2026-11-18',
        'note': 'Biedronka',
      });
      expect(calls[2].$2.path, '/api/v1/transactions/t-1');
      expect(calls[3].$1, 'PUT');
      expect(calls[4].$1, 'DELETE');
    });

    test('maps JSON error responses to ApiException', () async {
      final mock = MockClient(
        (_) async => _response(
          jsonEncode({'error': 'Category c-9 not found'}),
          404,
          reasonPhrase: 'Not Found',
        ),
      );

      final client = BurnRateClient(baseUrl, httpClient: mock, apiKey: apiKey);
      addTearDown(client.close);

      await expectLater(
        () => client.categories.getById('c-9'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', 'Category c-9 not found'),
        ),
      );
    });

    test(
      'falls back to reasonPhrase or HTTP status for non-JSON errors',
      () async {
        final mockWithPhrase = MockClient(
          (_) async => _response(
            '<html>Bad Gateway</html>',
            502,
            reasonPhrase: 'Bad Gateway',
          ),
        );
        final client1 = BurnRateClient(baseUrl, httpClient: mockWithPhrase);
        addTearDown(client1.close);

        await expectLater(
          () => client1.categories.list(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 502)
                .having((e) => e.message, 'message', 'Bad Gateway'),
          ),
        );

        final mockWithoutPhrase = MockClient(
          (_) async => _response(jsonEncode({'detail': 'oops'}), 500),
        );
        final client2 = BurnRateClient(baseUrl, httpClient: mockWithoutPhrase);
        addTearDown(client2.close);

        await expectLater(
          () => client2.categories.list(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 500)
                .having((e) => e.message, 'message', 'HTTP 500'),
          ),
        );
      },
    );

    test('times out when the response body never finishes', () async {
      final body = StreamController<List<int>>();
      addTearDown(body.close);
      final client = BurnRateClient(
        baseUrl,
        httpClient: MockClient.streaming(
          (_, _) async => http.StreamedResponse(body.stream, 200),
        ),
        timeout: const Duration(milliseconds: 20),
      );
      addTearDown(client.close);

      await expectLater(
        () => client.categories.list(),
        throwsA(isA<ApiConnectionException>()),
      );
    });

    test('reports a non-JSON success as ApiConnectionException', () async {
      final client = BurnRateClient(
        baseUrl,
        httpClient: MockClient(
          (_) async => http.Response('<html>Router login</html>', 200),
        ),
      );
      addTearDown(client.close);

      await expectLater(
        () => client.categories.list(),
        throwsA(
          isA<ApiConnectionException>().having(
            (e) => e.message,
            'message',
            contains('not from a Burn Rate server'),
          ),
        ),
      );
    });

    test('says when the server is older than the app', () async {
      for (final status in [200, 404]) {
        final client = BurnRateClient(
          baseUrl,
          httpClient: MockClient(
            (_) async => _response('[]', status, version: apiVersion - 1),
          ),
        );
        addTearDown(client.close);
        await expectLater(
          client.categories.list(),
          throwsA(isA<ServerTooOldException>()),
        );
      }
    });

    test(
      'wraps transport errors and timeouts in ApiConnectionException',
      () async {
        final failingMock = MockClient(
          (_) async => throw const SocketException('Connection refused'),
        );
        final client1 = BurnRateClient(baseUrl, httpClient: failingMock);
        addTearDown(client1.close);

        await expectLater(
          () => client1.categories.list(),
          throwsA(
            isA<ApiConnectionException>().having(
              (e) => e.message,
              'message',
              contains('Request failed:'),
            ),
          ),
        );

        final slowMock = MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return _response('[]', 200);
        });
        final client2 = BurnRateClient(
          baseUrl,
          httpClient: slowMock,
          timeout: const Duration(milliseconds: 20),
        );
        addTearDown(client2.close);

        await expectLater(
          () => client2.categories.list(),
          throwsA(
            isA<ApiConnectionException>().having(
              (e) => e.message,
              'message',
              contains('No response within'),
            ),
          ),
        );
      },
    );
  });
}
