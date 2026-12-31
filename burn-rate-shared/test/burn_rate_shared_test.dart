import 'package:burn_rate_shared/burn_rate_shared.dart';
import 'package:test/test.dart';

Matcher _throwsFormat(String message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group('TransactionType.parse', () {
    test('accepts every type name', () {
      for (final type in TransactionType.values) {
        expect(TransactionType.parse(type.name), type);
      }
    });

    test('rejects anything else', () {
      for (final invalid in [null, '', 'Expense', 'transfer', 1]) {
        expect(
          () => TransactionType.parse(invalid),
          _throwsFormat('must be one of: expense, income'),
          reason: 'Input: $invalid',
        );
      }
    });
  });

  group('parseDate', () {
    test('returns midnight UTC', () {
      expect(parseDate('2026-11-22'), DateTime.utc(2026, 11, 22));
      expect(parseDate('2028-02-29'), DateTime.utc(2028, 2, 29));
    });

    test('rejects impossible dates and other formats', () {
      for (final invalid in [
        null,
        20261122,
        '',
        '2026-02-30',
        '2026-02-29',
        '2026-13-01',
        '2026-00-10',
        '2026-1-5',
        '22-11-2026',
        '2026-11-22T00:00:00Z',
        ' 2026-11-22',
      ]) {
        expect(
          () => parseDate(invalid),
          _throwsFormat('must be a valid date in YYYY-MM-DD format'),
          reason: 'Input: $invalid',
        );
      }
    });
  });

  group('formatDate', () {
    test('pads year, month and day', () {
      expect(formatDate(DateTime(2026, 1, 5)), '2026-01-05');
      expect(formatDate(DateTime.utc(987, 12, 31)), '0987-12-31');
    });

    test('round-trips through parseDate', () {
      expect(formatDate(parseDate('2026-11-22')), '2026-11-22');
    });
  });
}
