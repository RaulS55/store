import '../models/money.dart';
import 'formatters.dart';

export '../models/money.dart';

/// Groups thousands with a dot and keeps two decimals with a comma.
String formatDecimalAmount(double value) {
  if (!value.isFinite) return '';
  final negative = value < 0;
  final cents = (value.abs() * 100).round();
  final whole = cents ~/ 100;
  final fraction = cents % 100;
  final grouped = MoneyFormat.groupDigits('$whole');
  final body = grouped.isEmpty ? '0' : grouped;
  final text = fraction == 0
      ? body
      : '$body,${fraction.toString().padLeft(2, '0')}';
  return negative ? '-$text' : text;
}

/// Order and invoice amounts. Pesos keep two decimals.
String formatOrderAmount(double value, MoneyCurrency view) {
  if (!value.isFinite) return '';
  if (view == MoneyCurrency.ars) return MoneyFormat.detailed(value);
  return formatQuotedAmount(value, view);
}

/// Price text for the selected view. Pesos stay on [MoneyFormat].
String formatQuotedAmount(double value, MoneyCurrency view) {
  if (!value.isFinite) return '';
  if (view == MoneyCurrency.ars) {
    final cents = (value.abs() * 100).round() % 100;
    if (cents == 0) return MoneyFormat.compact(value);
    return MoneyFormat.detailed(value);
  }
  final body = formatDecimalAmount(value);
  if (body.isEmpty) return '';
  return 'US\$$body';
}
