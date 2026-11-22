import 'package:intl/intl.dart';

class MoneyFormat {
  MoneyFormat({this.locale = 'pl_PL', this.currencyName = 'PLN'})
    : _format = NumberFormat.simpleCurrency(locale: locale, name: currencyName);

  final String locale;

  /// ISO 4217
  final String currencyName;

  final NumberFormat _format;

  String format(int amountMinor) => _format.format(amountMinor / 100);

  static final _amountPattern = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$');

  int? parse(String input) {
    final match = _amountPattern.firstMatch(
      input.replaceAll(RegExp(r'\s'), ''),
    );
    if (match == null) return null;
    final whole = int.parse(match.group(1)!);
    final fraction = int.parse((match.group(2) ?? '0').padRight(2, '0'));
    return whole * 100 + fraction;
  }
}
