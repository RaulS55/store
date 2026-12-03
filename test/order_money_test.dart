import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/models/order.dart';

import 'fakes/catalog_harness.dart';

void main() {
  test('a reserved dollar garment keeps the rate from that moment', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: true);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);
    final order = await seedTestOrder(store, product: product);
    final line = order.lines.first;

    expect(
      line.shownUnitPrice(
        MoneyCurrency.ars,
        currentRate: 1500,
        live: store.productById(product.id),
      ),
      1500,
    );
    expect(line.priceFrozen, isFalse);

    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    expect(order.lines.first.priceFrozen, isTrue);
    expect(order.lines.first.exchangeRate, 1500);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    expect(
      order.lines.first.shownUnitPrice(
        MoneyCurrency.ars,
        currentRate: store.dollarRate,
      ),
      1500,
    );
    expect(
      order.lines.first.shownUnitPrice(
        MoneyCurrency.usd,
        currentRate: store.dollarRate,
      ),
      1,
    );
    final stock = store.productById(product.id)!;
    expect(
      stock.sellingQuote.amountIn(MoneyCurrency.ars, currentRate: 2000),
      2000,
    );
    expect(
      stock.sellingQuote.amountIn(MoneyCurrency.usd, currentRate: 2000),
      1,
    );
  });

  test('an open draft follows the live dollar rate', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);
    final order = await seedTestOrder(store, product: product);

    expect(
      order.lines.first.shownUnitPrice(
        MoneyCurrency.ars,
        currentRate: store.dollarRate,
        live: store.productById(product.id),
      ),
      1500,
    );

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    expect(
      order.lines.first.shownUnitPrice(
        MoneyCurrency.ars,
        currentRate: store.dollarRate,
        live: store.productById(product.id),
      ),
      2000,
    );
    expect(order.lines.first.priceFrozen, isFalse);
    expect(order.subtotal, 1);
  });

  test('a hand-edited price freezes before the stock is reserved', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final order = await seedTestOrder(store);
    final lineKey = order.lines.first.lineKey;

    store.setLineUnitPrice(order.id, lineKey, 8000);
    expect(order.lines.first.priceFrozen, isTrue);
    expect(order.lines.first.exchangeRate, 1500);
    expect(order.lines.first.unitPrice, 8000);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    expect(
      order.lines.first.shownUnitPrice(MoneyCurrency.ars, currentRate: 2000),
      8000,
    );
    expect(
      order.lines.first.shownUnitPrice(MoneyCurrency.usd, currentRate: 2000),
      5.33,
    );
  });

  test(
    'deposit and payments keep the rate from when they were loaded',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
      final order = await seedTestOrder(store);

      expect(store.setOrderSena(order.id, 1500), isTrue);
      expect(
        store.setOrderPayments(order.id, [
          OrderPayment(
            amount: 1,
            createdAt: DateTime.utc(2026, 12, 2),
            currency: MoneyCurrency.usd,
          ),
        ]),
        isTrue,
      );
      expect(order.senaExchangeRate, 1500);
      expect(order.payments.single.exchangeRate, 1500);

      store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
      expect(order.shownSena(MoneyCurrency.ars, currentRate: 2000), 1500);
      expect(order.shownSena(MoneyCurrency.usd, currentRate: 2000), 1);
      expect(
        order.payments.single.shownAmount(MoneyCurrency.ars, currentRate: 2000),
        1500,
      );
      expect(
        order.payments.single.shownAmount(MoneyCurrency.usd, currentRate: 2000),
        1,
      );
    },
  );

  test('releasing the reservation lets a catalog price move again', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: true);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);
    final order = await seedTestOrder(store, product: product);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    expect(store.resetOrderStock(order.id), isTrue);
    expect(order.lines.first.priceFrozen, isFalse);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    expect(
      order.lines.first.shownUnitPrice(
        MoneyCurrency.ars,
        currentRate: 2000,
        live: store.productById(product.id),
      ),
      2000,
    );
  });

  test('closing the order freezes the line and the deposit', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);
    final order = await seedTestOrder(store, product: product);

    expect(store.closeOrder(order.id, sena: 1500), isTrue);
    expect(order.lines.first.priceFrozen, isTrue);
    expect(order.lines.first.exchangeRate, 1500);
    expect(order.sena, 1500);
    expect(order.senaExchangeRate, 1500);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    expect(
      order.lines.first.shownUnitPrice(MoneyCurrency.ars, currentRate: 2000),
      1500,
    );
    expect(order.shownRemaining(MoneyCurrency.ars, currentRate: 2000), 0);
    expect(order.shownRemaining(MoneyCurrency.usd, currentRate: 2000), 0);
  });
}
