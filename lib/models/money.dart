import 'company.dart';

enum MoneyCurrency {
  ars,
  usd;

  static MoneyCurrency fromStorage(String? value) {
    if (value == usd.name) return usd;
    return ars;
  }
}

/// A price as it was typed, plus the rate locked when it stopped moving.
class MoneyQuote {
  const MoneyQuote({
    required this.amount,
    this.currency = MoneyCurrency.ars,
    this.frozenRate,
  });

  /// Number entered in [currency].
  final double amount;

  /// Currency of [amount]. Old records stay in pesos.
  final MoneyCurrency currency;

  /// Peso value of one dollar at the moment this amount was fixed.
  /// Null while the other currency still follows the live rate.
  final double? frozenRate;

  /// [view] in the requested currency.
  ///
  /// The same currency returns [amount]. The other currency uses [frozenRate]
  /// when it is set, and [currentRate] while the amount is still in stock.
  /// Returns null when a conversion needs a rate and none is available.
  double? amountIn(MoneyCurrency view, {double? currentRate}) {
    if (!amount.isFinite) return null;
    if (view == currency) return _cents(amount);
    final rate =
        normalizeDollarRate(frozenRate) ?? normalizeDollarRate(currentRate);
    if (rate == null) return null;
    final converted = currency == MoneyCurrency.usd
        ? amount * rate
        : amount / rate;
    if (!converted.isFinite) return null;
    return _cents(converted);
  }
}

/// Pesos unless a rate exists and the company asked for the dollar view.
MoneyCurrency moneyView({
  required bool showPricesInDollars,
  required double? dollarRate,
}) {
  if (showPricesInDollars && normalizeDollarRate(dollarRate) != null) {
    return MoneyCurrency.usd;
  }
  return MoneyCurrency.ars;
}

/// Visible amount for [quote] in the company view.
double? shownAmount(
  MoneyQuote quote, {
  required bool showPricesInDollars,
  required double? dollarRate,
}) {
  return quote.amountIn(
    moneyView(showPricesInDollars: showPricesInDollars, dollarRate: dollarRate),
    currentRate: dollarRate,
  );
}

double _cents(double value) => (value * 100).round() / 100;
