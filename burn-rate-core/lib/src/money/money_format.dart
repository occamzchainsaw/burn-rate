import 'dart:math';

import 'package:intl/intl.dart';

class MoneyFormat {
  MoneyFormat({this.locale = 'pl_PL', this.currencyName = 'PLN'})
    : _format = NumberFormat.simpleCurrency(locale: locale, name: currencyName);

  final String locale;

  /// ISO 4217
  final String currencyName;

  final NumberFormat _format;

  /// Decimal places of the currency: 2 for PLN, 0 for JPY, 3 for KWD
  int get decimalDigits => _format.decimalDigits ?? 2;

  int get _minorPerMajor => pow(10, decimalDigits).toInt();

  String format(int amountMinor) =>
      _format.format(amountMinor / _minorPerMajor);

  /// The amount without a currency symbol or grouping, as [parse] accepts it.
  String formatPlain(int amountMinor) {
    final whole = '${amountMinor ~/ _minorPerMajor}';
    if (decimalDigits == 0) return whole;
    final fraction = '${amountMinor % _minorPerMajor}'.padLeft(
      decimalDigits,
      '0',
    );
    return '$whole${_format.symbols.DECIMAL_SEP}$fraction';
  }

  static final _amountPattern = RegExp(r'^(\d{1,12})(?:[.,](\d+))?$');

  /// Minor units, or null if [input] is not an amount in this currency.
  int? parse(String input) {
    final match = _amountPattern.firstMatch(
      input.replaceAll(RegExp(r'\s'), ''),
    );
    if (match == null) return null;
    final fraction = match.group(2) ?? '';
    if (fraction.length > decimalDigits) return null;
    return int.parse(match.group(1)! + fraction.padRight(decimalDigits, '0'));
  }
}
