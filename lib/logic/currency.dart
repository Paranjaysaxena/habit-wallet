import 'package:intl/intl.dart';

class Currency {
  final String code;
  final String symbol;
  final String name;
  final String locale;
  const Currency(this.code, this.symbol, this.name, this.locale);
}

const currencies = <Currency>[
  Currency('INR', '₹', 'Indian Rupee', 'en_IN'),
  Currency('USD', '\$', 'US Dollar', 'en_US'),
  Currency('EUR', '€', 'Euro', 'en_IE'),
  Currency('GBP', '£', 'British Pound', 'en_GB'),
  Currency('JPY', '¥', 'Japanese Yen', 'en_US'),
  Currency('AUD', 'A\$', 'Australian Dollar', 'en_AU'),
  Currency('CAD', 'C\$', 'Canadian Dollar', 'en_CA'),
  Currency('SGD', 'S\$', 'Singapore Dollar', 'en_SG'),
  Currency('AED', 'AED ', 'UAE Dirham', 'en_US'),
  Currency('CHF', 'CHF ', 'Swiss Franc', 'en_US'),
  Currency('COIN', '🪙 ', 'Coins', 'en_US'),
  Currency('PTS', '⭐ ', 'Points', 'en_US'),
];

Currency currencyFor(String code) => currencies.firstWhere((c) => c.code == code, orElse: () => currencies.first);

/// Formats an amount like "₹1,250" or "₹12.50". [signed] adds "+" for
/// positive values; negative values always get a leading "−".
String formatMoney(double amount, String code, {bool signed = false}) {
  final c = currencyFor(code);
  final whole = amount == amount.roundToDouble();
  final f = NumberFormat.decimalPatternDigits(locale: c.locale, decimalDigits: whole ? 0 : 2);
  final body = '${c.symbol}${f.format(amount.abs())}';
  if (amount < 0) return '−$body';
  if (signed && amount > 0) return '+$body';
  return body;
}
