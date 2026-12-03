import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/formatters.dart';
import 'package:store_app/data/money.dart';
import 'package:store_app/models/company.dart';

void main() {
  test('stock priced in dollars follows the live rate in pesos', () {
    const garment = MoneyQuote(amount: 1, currency: MoneyCurrency.usd);

    expect(garment.amountIn(MoneyCurrency.usd, currentRate: 1500), 1);
    expect(garment.amountIn(MoneyCurrency.ars, currentRate: 1500), 1500);

    expect(garment.amountIn(MoneyCurrency.usd, currentRate: 2000), 1);
    expect(garment.amountIn(MoneyCurrency.ars, currentRate: 2000), 2000);
  });

  test('stock priced in pesos keeps pesos and moves only in dollars', () {
    const garment = MoneyQuote(amount: 1500);

    expect(garment.amountIn(MoneyCurrency.ars, currentRate: 1500), 1500);
    expect(garment.amountIn(MoneyCurrency.usd, currentRate: 1500), 1);

    expect(garment.amountIn(MoneyCurrency.ars, currentRate: 2000), 1500);
    expect(garment.amountIn(MoneyCurrency.usd, currentRate: 2000), 0.75);
  });

  test('a reserved or sold amount keeps both currencies', () {
    const soldDollars = MoneyQuote(
      amount: 1,
      currency: MoneyCurrency.usd,
      frozenRate: 1500,
    );
    expect(soldDollars.amountIn(MoneyCurrency.ars, currentRate: 2000), 1500);
    expect(soldDollars.amountIn(MoneyCurrency.usd, currentRate: 2000), 1);

    const soldPesos = MoneyQuote(amount: 1500, frozenRate: 1500);
    expect(soldPesos.amountIn(MoneyCurrency.ars, currentRate: 2000), 1500);
    expect(soldPesos.amountIn(MoneyCurrency.usd, currentRate: 2000), 1);
    expect(soldPesos.amountIn(MoneyCurrency.usd), 1);
  });

  test('without a rate the peso amount stays and dollars are unavailable', () {
    const pesos = MoneyQuote(amount: 1500);
    expect(pesos.amountIn(MoneyCurrency.ars), 1500);
    expect(pesos.amountIn(MoneyCurrency.usd), isNull);

    const dollars = MoneyQuote(amount: 1, currency: MoneyCurrency.usd);
    expect(dollars.amountIn(MoneyCurrency.usd), 1);
    expect(dollars.amountIn(MoneyCurrency.ars), isNull);

    expect(
      moneyView(showPricesInDollars: true, dollarRate: null),
      MoneyCurrency.ars,
    );
    expect(
      shownAmount(pesos, showPricesInDollars: true, dollarRate: null),
      1500,
    );
    expect(
      shownAmount(pesos, showPricesInDollars: false, dollarRate: 1500),
      1500,
    );
    expect(
      shownAmount(dollars, showPricesInDollars: true, dollarRate: 1500),
      1,
    );
    expect(MoneyCurrency.fromStorage(null), MoneyCurrency.ars);
    expect(MoneyCurrency.fromStorage('usd'), MoneyCurrency.usd);
  });

  test('dollar amounts and the rate use a comma for decimals', () {
    expect(formatDecimalAmount(1), '1');
    expect(formatDecimalAmount(1.5), '1,50');
    expect(formatDecimalAmount(0.75), '0,75');
    expect(formatQuotedAmount(1, MoneyCurrency.usd), r'US$1');
    expect(formatQuotedAmount(1.5, MoneyCurrency.usd), r'US$1,50');
    expect(formatQuotedAmount(0.75, MoneyCurrency.usd), r'US$0,75');
    expect(formatQuotedAmount(1500, MoneyCurrency.ars), r'$1.500');
    expect(formatQuotedAmount(1495.5, MoneyCurrency.ars), r'$1.495,50');
    expect(formatDollarRate(1495.5), '1.495,50');
    expect(parseDollarRate('1,50'), 1.5);
    expect(parseDollarRate('1495,50'), 1495.5);

    expect(MoneyFormat.parse('1.500'), 1500);
    expect(MoneyFormat.parse('12.500'), 12500);
    expect(MoneyFormat.parse('1,50'), 150);
  });
}
