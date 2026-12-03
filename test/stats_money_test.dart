import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/expense.dart';
import 'package:store_app/models/money.dart';

import 'fakes/catalog_harness.dart';

void main() {
  final stamp = DateTime.utc(2026, 9, 11);

  test('an expense keeps the rate from the moment it was saved', () {
    final expense = Expense(
      id: 'e1',
      amount: 1,
      currency: MoneyCurrency.usd,
      exchangeRate: 1500,
      note: 'Viaje',
      createdAt: stamp,
      updatedAt: stamp,
    );
    final stored = Expense.fromMap(expense.id, expense.toMap());
    expect(stored.currency, MoneyCurrency.usd);
    expect(stored.exchangeRate, 1500);
    expect(stored.shownAmount(MoneyCurrency.ars, currentRate: 2000), 1500);
    expect(stored.shownAmount(MoneyCurrency.usd, currentRate: 2000), 1);
  });

  test('company stats freeze sales, costs and expenses', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final product = testProduct(
      id: 'p1',
      stock: 2,
      price: 1,
      priceCurrency: MoneyCurrency.usd,
    );
    final order = await seedTestOrder(store, product: product);
    expect(store.closeOrder(order.id), isTrue);
    await store.upsertLot(
      testLot(
        id: 'l1',
        cost: 10,
        quantity: 2,
        unitCost: 5,
      ).copyWith(costCurrency: MoneyCurrency.usd, costExchangeRate: 1500),
    );
    await store.upsertExpense(
      Expense(
        id: 'e1',
        amount: 1,
        currency: MoneyCurrency.usd,
        exchangeRate: 1500,
        note: 'Viaje',
        createdAt: stamp,
        updatedAt: stamp,
      ),
    );

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: false);
    final pesos = store.statsForCompany();
    expect(pesos.availableUnits, 1);
    expect(pesos.soldUnits, 1);
    expect(pesos.availableValue, 2000);
    expect(pesos.soldValue, 1500);
    expect(pesos.lotCost, 15000);
    expect(pesos.otherExpenses, 1500);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    final dollars = store.statsForCompany();
    expect(dollars.availableValue, 1);
    expect(dollars.soldValue, 1);
    expect(dollars.lotCost, 10);
    expect(dollars.otherExpenses, 1);
  });
}
