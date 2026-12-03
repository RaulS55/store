import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/lot.dart';
import 'package:store_app/models/money.dart';

import 'fakes/catalog_harness.dart';

void main() {
  final stamp = DateTime.utc(2026, 9, 11);

  test('a lot keeps the cost and outside sale at the rate of that save', () {
    final lot = Lot(
      id: 'l1',
      cost: 10,
      costCurrency: MoneyCurrency.usd,
      costExchangeRate: 1500,
      quantity: 10,
      unitCost: 1,
      soldElsewhere: 2,
      soldElsewhereCurrency: MoneyCurrency.usd,
      soldElsewhereExchangeRate: 1500,
      createdAt: stamp,
      updatedAt: stamp,
    );
    final stored = Lot.fromMap(lot.id, lot.toMap());
    expect(stored.costCurrency, MoneyCurrency.usd);
    expect(stored.costExchangeRate, 1500);
    expect(stored.soldElsewhereExchangeRate, 1500);
    expect(stored.shownCost(MoneyCurrency.ars, currentRate: 2000), 15000);
    expect(stored.shownCost(MoneyCurrency.usd, currentRate: 2000), 10);
    expect(
      stored.shownSoldElsewhere(MoneyCurrency.ars, currentRate: 2000),
      3000,
    );
    expect(stored.shownSoldElsewhere(MoneyCurrency.usd, currentRate: 2000), 2);
  });

  test('sold lot units stay frozen while stock follows the new rate', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final lot = testLot(id: 'l1', cost: 10, quantity: 10, unitCost: 1).copyWith(
      costCurrency: MoneyCurrency.usd,
      costExchangeRate: 1500,
      soldElsewhere: 2,
      soldElsewhereCurrency: MoneyCurrency.usd,
      soldElsewhereExchangeRate: 1500,
    );
    await store.upsertLot(lot);
    final product = testProduct(
      id: 'p1',
      lotId: 'l1',
      stock: 8,
      price: 1,
      priceCurrency: MoneyCurrency.usd,
    );
    final order = await seedTestOrder(store, product: product);
    expect(store.closeOrder(order.id), isTrue);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: false);
    final pesos = store.statsForLot(store.lotById('l1')!);
    expect(pesos.soldValue, 4500);
    expect(pesos.availableValue, 14000);
    expect(pesos.soldUnits, 1);
    expect(pesos.availableUnits, 7);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    final dollars = store.statsForLot(store.lotById('l1')!);
    expect(dollars.soldValue, 3);
    expect(dollars.availableValue, 7);
    expect(
      store.lotById('l1')!.shownCost(MoneyCurrency.usd, currentRate: 2000),
      10,
    );
  });
}
