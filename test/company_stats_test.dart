import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/company_stats.dart';
import 'package:store_app/models/order.dart';
import 'package:store_app/models/product.dart';

import 'fakes/catalog_harness.dart';

DraftOrder closedOrder({
  required Product product,
  required int quantity,
  required DateTime closedAt,
  String id = 'o-closed',
  double? unitPriceOverride,
}) {
  return DraftOrder(
    id: id,
    orderNumber: id,
    customer: testCustomer(),
    lines: [
      OrderLine(
        product: product,
        variant: product.variants.first,
        quantity: quantity,
        unitPriceOverride: unitPriceOverride,
      ),
    ],
    status: OrderStatus.cerrado,
    createdAt: closedAt,
    updatedAt: closedAt,
    closedAt: closedAt,
  );
}

void main() {
  test('empty catalog has no garments and no sales', () {
    final stats = computeCompanyStats(
      products: const [],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.garmentUnits, 0);
    expect(stats.availableUnits, 0);
    expect(stats.reservedUnits, 0);
    expect(stats.availableValue, 0);
    expect(stats.reservedValue, 0);
    expect(stats.reservedPaid, 0);
    expect(stats.reservedCustomerCredit, 0);
    expect(stats.reservedRemaining, 0);
    expect(stats.garmentValue, 0);
    expect(stats.soldUnits, 0);
    expect(stats.soldValue, 0);
    expect(stats.lotCost, 0);
    expect(stats.otherExpenses, 0);
    expect(stats.expectedGross, 0);
    expect(stats.expectedNet, 0);
    expect(stats.expectedNetAfterExpenses, 0);
  });

  test('available garments add units and retail value', () {
    final stats = computeCompanyStats(
      products: [
        testProduct(id: 'p1', stock: 8, price: 15000),
        testProduct(id: 'p2', stock: 2, price: 20000),
      ],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.garmentUnits, 10);
    expect(stats.availableUnits, 10);
    expect(stats.reservedUnits, 0);
    expect(stats.availableValue, 160000);
    expect(stats.reservedValue, 0);
    expect(stats.garmentValue, 160000);
    expect(stats.soldUnits, 0);
    expect(stats.soldValue, 0);
    expect(stats.lotCost, 0);
    expect(stats.otherExpenses, 0);
    expect(stats.expectedGross, 160000);
    expect(stats.expectedNet, 160000);
    expect(stats.expectedNetAfterExpenses, 160000);
  });

  test('deleted products are ignored', () {
    final stats = computeCompanyStats(
      products: [
        testProduct(id: 'p1', stock: 8, price: 15000),
        testProduct(
          id: 'p2',
          stock: 4,
          price: 20000,
          deletedAt: DateTime.utc(2026, 9, 11),
        ),
      ],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.garmentUnits, 8);
    expect(stats.garmentValue, 120000);
  });

  test('closed orders count sold garments and keep remaining stock', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(id: 'p1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    expect(store.closeOrder(order.id), isTrue);

    final stats = store.statsForCompany();
    expect(stats.soldUnits, 1);
    expect(stats.availableUnits, 7);
    expect(stats.reservedUnits, 0);
    expect(stats.garmentUnits, 7);
    expect(stats.soldValue, 15000);
    expect(stats.availableValue, 105000);
    expect(stats.reservedValue, 0);
    expect(stats.garmentValue, 105000);
  });

  test('reserved stock counts as garments still in the store', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(id: 'p1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final stats = store.statsForCompany();
    expect(stats.availableUnits, 6);
    expect(stats.reservedUnits, 2);
    expect(stats.garmentUnits, 8);
    expect(stats.soldUnits, 0);
    expect(stats.availableValue, 90000);
    expect(stats.reservedValue, 30000);
    expect(stats.reservedPaid, 0);
    expect(stats.reservedCustomerCredit, 0);
    expect(stats.reservedRemaining, 30000);
    expect(stats.garmentValue, 120000);
    expect(stats.soldValue, 0);
  });

  test('reserved stock uses the sale override when present', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(id: 'p1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    store.setLineUnitPrice(order.id, order.lines.first.lineKey, 10000);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final stats = store.statsForCompany();
    expect(stats.availableUnits, 6);
    expect(stats.reservedUnits, 2);
    expect(stats.soldUnits, 0);
    expect(stats.availableValue, 90000);
    expect(stats.reservedValue, 20000);
    expect(stats.soldValue, 0);
  });

  test(
    'open orders count deposit and payments against reserved value',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      final product = testProduct(id: 'p1', stock: 8, price: 15000);
      await store.upsertProduct(product);
      final order = await seedTestOrder(store, product: product);
      store.setLineQty(order.id, order.lines.first.lineKey, 2);
      expect(store.saveOrderStock(order.id), SaveStockResult.saved);
      expect(store.setOrderSena(order.id, 5000), isTrue);
      expect(
        store.setOrderPayments(order.id, [
          OrderPayment(amount: 3000, createdAt: DateTime.utc(2026, 10, 1)),
        ]),
        isTrue,
      );

      final other = await seedTestCustomer(
        store,
        customer: testCustomer(id: 'c-other', name: 'Ana López'),
      );
      final closed = store.createOrder(other);
      final live = store.productById('p1')!;
      store.addToOrder(live, live.variants.first);
      expect(store.setOrderSena(closed.id, 4000), isTrue);
      expect(store.closeOrder(closed.id), isTrue);

      final stats = store.statsForCompany();
      expect(stats.reservedValue, 30000);
      expect(stats.reservedPaid, 8000);
      expect(stats.reservedCustomerCredit, 0);
      expect(stats.reservedRemaining, 22000);
      expect(stats.soldValue, 15000);
    },
  );

  test('a deposit above reserved clothes becomes customer credit', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(id: 'p1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    expect(store.setOrderSena(order.id, 25000), isTrue);
    expect(
      store.setOrderPayments(order.id, [
        OrderPayment(amount: 15000, createdAt: DateTime.utc(2026, 10, 2)),
      ]),
      isTrue,
    );

    final stats = store.statsForCompany();
    expect(stats.reservedUnits, 2);
    expect(stats.reservedValue, 30000);
    expect(stats.reservedPaid, 40000);
    expect(stats.reservedCustomerCredit, 10000);
    expect(stats.reservedRemaining, 0);
  });

  test(
    'customer credit on one order does not reduce what another still owes',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      final product = testProduct(id: 'p1', stock: 8, price: 15000);
      await store.upsertProduct(product);
      final overpaid = await seedTestOrder(store, product: product);
      store.setLineQty(overpaid.id, overpaid.lines.first.lineKey, 2);
      expect(store.saveOrderStock(overpaid.id), SaveStockResult.saved);
      expect(store.setOrderSena(overpaid.id, 40000), isTrue);

      final other = await seedTestCustomer(
        store,
        customer: testCustomer(id: 'c-other', name: 'Ana López'),
      );
      final owing = store.createOrder(other);
      final live = store.productById('p1')!;
      store.addToOrder(live, live.variants.first);
      expect(store.saveOrderStock(owing.id), SaveStockResult.saved);
      expect(store.setOrderSena(owing.id, 5000), isTrue);

      final stats = store.statsForCompany();
      expect(stats.reservedValue, 45000);
      expect(stats.reservedPaid, 45000);
      expect(stats.reservedCustomerCredit, 10000);
      expect(stats.reservedRemaining, 10000);
    },
  );

  test('sold totals use the sale override instead of list price', () {
    final product = testProduct(id: 'p1', stock: 7, price: 15000);
    final stats = computeCompanyStats(
      products: [product],
      openOrders: const [],
      closedOrders: [
        closedOrder(
          product: product,
          quantity: 1,
          closedAt: DateTime.utc(2026, 9, 20),
          unitPriceOverride: 10000,
        ),
      ],
    );
    expect(stats.soldUnits, 1);
    expect(stats.soldValue, 10000);
    expect(stats.garmentUnits, 7);
    expect(stats.garmentValue, 105000);
  });

  test('date range keeps current stock and filters sold by closedAt', () {
    final product = testProduct(id: 'p1', stock: 5, price: 10000);
    final march = closedOrder(
      id: 'o-march',
      product: product,
      quantity: 2,
      closedAt: DateTime.utc(2026, 3, 10, 15),
    );
    final september = closedOrder(
      id: 'o-sept',
      product: product,
      quantity: 1,
      closedAt: DateTime.utc(2026, 9, 15, 18),
    );
    final all = computeCompanyStats(
      products: [product],
      openOrders: const [],
      closedOrders: [march, september],
    );
    expect(all.garmentUnits, 5);
    expect(all.soldUnits, 3);
    expect(all.soldValue, 30000);

    final range = currentMonthLocalRange(DateTime(2026, 9, 29));
    final month = computeCompanyStats(
      products: [product],
      openOrders: const [],
      closedOrders: [march, september],
      from: range.from,
      to: range.to,
    );
    expect(month.garmentUnits, 5);
    expect(month.soldUnits, 1);
    expect(month.soldValue, 10000);

    final custom = inclusiveLocalDayRange(
      DateTime(2026, 3, 1),
      DateTime(2026, 3, 31),
    );
    final marchStats = computeCompanyStats(
      products: [product],
      openOrders: const [],
      closedOrders: [march, september],
      from: custom.from,
      to: custom.to,
    );
    expect(marchStats.soldUnits, 2);
    expect(marchStats.soldValue, 20000);
    expect(marchStats.garmentUnits, 5);
  });

  test('lot costs add expected gross and net profit', () {
    final lot = testLot(id: 'l1', cost: 40000, soldElsewhere: 10000);
    final stats = computeCompanyStats(
      products: [testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000)],
      openOrders: const [],
      closedOrders: const [],
      lots: [lot],
    );
    expect(stats.lotCost, 40000);
    expect(stats.otherExpenses, 0);
    expect(stats.availableValue, 120000);
    expect(stats.expectedGross, 130000);
    expect(stats.expectedNet, 90000);
    expect(stats.expectedNetAfterExpenses, 90000);
  });

  test('several lots sum cost and other-channel sales', () {
    final stats = computeCompanyStats(
      products: [
        testProduct(id: 'p1', lotId: 'l1', stock: 2, price: 10000),
        testProduct(id: 'p2', lotId: 'l2', stock: 1, price: 20000),
      ],
      openOrders: const [],
      closedOrders: const [],
      lots: [
        testLot(id: 'l1', cost: 40000, soldElsewhere: 5000),
        testLot(id: 'l2', cost: 25000, soldElsewhere: 3000),
      ],
    );
    expect(stats.lotCost, 65000);
    expect(stats.availableValue, 40000);
    expect(stats.expectedGross, 48000);
    expect(stats.expectedNet, -17000);
  });

  test('deleted lots are ignored in company lot totals', () {
    final stats = computeCompanyStats(
      products: [testProduct(id: 'p1', stock: 2, price: 10000)],
      openOrders: const [],
      closedOrders: const [],
      lots: [
        testLot(id: 'l1', cost: 40000),
        testLot(id: 'l2', cost: 25000, deletedAt: DateTime.utc(2026, 9, 11)),
      ],
    );
    expect(stats.lotCost, 40000);
    expect(stats.expectedGross, 20000);
    expect(stats.expectedNet, -20000);
  });

  test('expected lot profit keeps all-time sales when a date range is set', () {
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 5, price: 10000);
    final march = closedOrder(
      id: 'o-march',
      product: product,
      quantity: 2,
      closedAt: DateTime.utc(2026, 3, 10, 15),
    );
    final september = closedOrder(
      id: 'o-sept',
      product: product,
      quantity: 1,
      closedAt: DateTime.utc(2026, 9, 15, 18),
    );
    final range = currentMonthLocalRange(DateTime(2026, 9, 29));
    final stats = computeCompanyStats(
      products: [product],
      openOrders: const [],
      closedOrders: [march, september],
      lots: [testLot(id: 'l1', cost: 40000)],
      from: range.from,
      to: range.to,
    );
    expect(stats.soldValue, 10000);
    expect(stats.lotCost, 40000);
    expect(stats.expectedGross, 80000);
    expect(stats.expectedNet, 40000);
  });

  test('other expenses leave lot profit and reduce profit after expenses', () {
    final stats = computeCompanyStats(
      products: [testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000)],
      openOrders: const [],
      closedOrders: const [],
      lots: [testLot(id: 'l1', cost: 40000, soldElsewhere: 10000)],
      expenses: [
        testExpense(id: 'e1', amount: 15000, note: 'Viaje'),
        testExpense(id: 'e2', amount: 5000, note: 'Sueldo'),
      ],
    );
    expect(stats.lotCost, 40000);
    expect(stats.otherExpenses, 20000);
    expect(stats.expectedGross, 130000);
    expect(stats.expectedNet, 90000);
    expect(stats.expectedNetAfterExpenses, 70000);
  });

  test('deleted expenses are ignored in company totals', () {
    final stats = computeCompanyStats(
      products: [testProduct(id: 'p1', stock: 2, price: 10000)],
      openOrders: const [],
      closedOrders: const [],
      lots: const [],
      expenses: [
        testExpense(id: 'e1', amount: 4000),
        testExpense(
          id: 'e2',
          amount: 8000,
          deletedAt: DateTime.utc(2026, 9, 11),
        ),
      ],
    );
    expect(stats.otherExpenses, 4000);
    expect(stats.expectedGross, 20000);
    expect(stats.expectedNet, 20000);
    expect(stats.expectedNetAfterExpenses, 16000);
  });

  test('inclusive day range covers the whole local day', () {
    final range = inclusiveLocalDayRange(
      DateTime(2026, 9, 15, 10),
      DateTime(2026, 9, 15, 18),
    );
    expect(
      isWithinInclusiveRange(DateTime(2026, 9, 15, 8), range.from, range.to),
      isTrue,
    );
    expect(
      isWithinInclusiveRange(
        DateTime(2026, 9, 14, 23, 59),
        range.from,
        range.to,
      ),
      isFalse,
    );
    expect(
      isWithinInclusiveRange(DateTime(2026, 9, 16), range.from, range.to),
      isFalse,
    );
  });

  test('offer price values available stock and keeps closed sales', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(
      id: 'p1',
      stock: 8,
      price: 15000,
      salePrice: 10000,
    );
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    expect(order.lines.first.listPrice, 15000);
    expect(order.lines.first.unitPrice, 10000);
    expect(order.lines.first.hasCustomPrice, isFalse);
    expect(store.closeOrder(order.id), isTrue);

    var stats = store.statsForCompany();
    expect(stats.soldUnits, 1);
    expect(stats.soldValue, 10000);
    expect(stats.availableUnits, 7);
    expect(stats.availableValue, 70000);

    await store.upsertProduct(
      store.productById('p1')!.copyWith(clearSalePrice: true),
    );
    stats = store.statsForCompany();
    expect(stats.soldValue, 10000);
    expect(stats.availableValue, 105000);
    expect(stats.expectedGross, 115000);
  });

  test(
    'reserved stock uses the offer price unless the line overrides it',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      final product = testProduct(
        id: 'p1',
        stock: 8,
        price: 15000,
        salePrice: 10000,
      );
      await store.upsertProduct(product);
      final order = await seedTestOrder(store, product: product);
      store.setLineQty(order.id, order.lines.first.lineKey, 2);
      expect(store.saveOrderStock(order.id), SaveStockResult.saved);

      var stats = store.statsForCompany();
      expect(stats.availableValue, 60000);
      expect(stats.reservedValue, 20000);

      store.setLineUnitPrice(order.id, order.lines.first.lineKey, 12000);
      stats = store.statsForCompany();
      expect(stats.reservedValue, 24000);
      expect(stats.availableValue, 60000);
      expect(order.lines.first.hasCustomPrice, isTrue);
    },
  );

  test('reserved garments count as sold when asked', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final product = testProduct(id: 'p1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final plain = store.statsForCompany();
    final counted = store.statsForCompany(countReservedAsSold: true);
    expect(counted.soldUnits, 2);
    expect(counted.soldValue, 30000);
    expect(counted.reservedUnits, 0);
    expect(counted.reservedValue, 0);
    expect(counted.reservedPaid, 0);
    expect(counted.reservedCustomerCredit, 0);
    expect(counted.reservedRemaining, 0);
    expect(counted.availableUnits, plain.availableUnits);
    expect(counted.availableValue, plain.availableValue);
    expect(counted.garmentUnits, plain.garmentUnits);
    expect(counted.garmentValue, plain.garmentValue);
    expect(counted.expectedGross, plain.expectedGross);
    expect(counted.expectedNet, plain.expectedNet);
    expect(counted.expectedNetAfterExpenses, plain.expectedNetAfterExpenses);
  });

  test(
    'a date range still adds current reservations when they count as sold',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      final product = testProduct(id: 'p1', stock: 8, price: 15000);
      await store.upsertProduct(product);
      final reserved = await seedTestOrder(store, product: product);
      store.setLineQty(reserved.id, reserved.lines.first.lineKey, 2);
      expect(store.saveOrderStock(reserved.id), SaveStockResult.saved);

      final other = await seedTestCustomer(
        store,
        customer: testCustomer(id: 'c-other', name: 'Ana López'),
      );
      final closed = store.createOrder(other);
      final live = store.productById('p1')!;
      store.addToOrder(live, live.variants.first);
      expect(store.closeOrder(closed.id), isTrue);

      final range = inclusiveLocalDayRange(
        DateTime(2020, 1, 1),
        DateTime(2020, 1, 31),
      );
      final plain = store.statsForCompany(from: range.from, to: range.to);
      final counted = store.statsForCompany(
        from: range.from,
        to: range.to,
        countReservedAsSold: true,
      );
      expect(plain.soldUnits, 0);
      expect(plain.reservedUnits, 2);
      expect(counted.soldUnits, 2);
      expect(counted.soldValue, plain.reservedValue);
      expect(counted.reservedUnits, 0);
      expect(counted.garmentUnits, plain.garmentUnits);
      expect(counted.expectedGross, plain.expectedGross);
      expect(counted.expectedNet, plain.expectedNet);
    },
  );
}
