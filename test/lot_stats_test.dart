import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/lot_stats.dart';
import 'package:store_app/models/order.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/models/stock_layer.dart';

import 'fakes/catalog_harness.dart';

void main() {
  test(
    'unsold lot with no garments still has the full investment to recover',
    () {
      final lot = testLot(cost: 40000, quantity: null, unitCost: null);
      final stats = computeLotStats(
        lot: lot,
        products: const [],
        openOrders: const [],
        closedOrders: const [],
      );
      expect(stats.garmentUnits, 0);
      expect(stats.availableUnits, 0);
      expect(stats.reservedUnits, 0);
      expect(stats.soldUnits, 0);
      expect(stats.unitPrice, isNull);
      expect(stats.soldValue, 0);
      expect(stats.reservedValue, 0);
      expect(stats.availableValue, 0);
      expect(stats.soldInAppValue, 0);
      expect(stats.expectedValue, 0);
      expect(stats.recoveryRemainingPercent, 100);
      expect(stats.recoveredPercent, 0);
      expect(stats.currentProfit, 0);
      expect(stats.expectedProfit, 0);
    },
  );

  test('assigned garments add their retail value and unit price', () {
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    final stats = computeLotStats(
      lot: lot,
      products: [testProduct(lotId: 'l1', stock: 8, price: 15000)],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.garmentUnits, 8);
    expect(stats.availableUnits, 8);
    expect(stats.unitPrice, 4000);
    expect(stats.categories, hasLength(1));
    expect(stats.categories.single.category, 'Remeras');
    expect(stats.categories.single.available, 8);
    expect(stats.expectedValue, 120000);
    expect(stats.availableValue, 120000);
    expect(stats.soldValue, 0);
    expect(stats.recoveryRemainingPercent, 100);
    expect(stats.currentProfit, 0);
    expect(stats.expectedProfit, 80000);
  });

  test(
    'closed orders count sold garments and reduce remaining recovery',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
      await store.upsertLot(lot);
      final product = testProduct(
        id: 'p1',
        lotId: 'l1',
        stock: 8,
        price: 15000,
      );
      await store.upsertProduct(product);
      final order = await seedTestOrder(store, product: product);
      expect(store.closeOrder(order.id), isTrue);

      final stats = store.statsForLot(lot);
      expect(stats.soldUnits, 1);
      expect(stats.availableUnits, 7);
      expect(stats.reservedUnits, 0);
      expect(stats.garmentUnits, 8);
      expect(stats.soldValue, 15000);
      expect(stats.soldInAppValue, 15000);
      expect(stats.availableValue, 105000);
      expect(stats.expectedValue, 120000);
      expect(stats.recoveryRemainingPercent, 62.5);
      expect(stats.recoveredPercent, 37.5);
      expect(stats.currentProfit, 0);
      expect(stats.expectedProfit, 80000);
    },
  );

  test('reserved stock counts its price without counting as sold', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final stats = store.statsForLot(store.lotById('l1')!);
    expect(stats.availableUnits, 6);
    expect(stats.reservedUnits, 2);
    expect(stats.soldUnits, 0);
    expect(stats.garmentUnits, 8);
    expect(stats.reservedValue, 30000);
    expect(stats.availableValue, 90000);
    expect(stats.soldValue, 0);
    expect(stats.soldInAppValue, 0);
    expect(stats.expectedValue, 120000);
    expect(stats.recoveryRemainingPercent, 100);
    expect(stats.currentProfit, 0);
    expect(stats.expectedProfit, 80000);
  });

  test('reserved garments count as sold when asked', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', cost: 20000, quantity: 8, unitCost: 2500);
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final liveLot = store.lotById('l1')!;
    final plain = store.statsForLot(liveLot);
    final counted = store.statsForLot(liveLot, countReservedAsSold: true);
    expect(plain.reservedUnits, 2);
    expect(plain.soldUnits, 0);
    expect(plain.currentProfit, 0);
    expect(plain.recoveredPercent, 0);
    expect(counted.availableUnits, plain.availableUnits);
    expect(counted.reservedUnits, 0);
    expect(counted.soldUnits, 2);
    expect(counted.reservedValue, 0);
    expect(counted.soldValue, 30000);
    expect(counted.soldInAppValue, 30000);
    expect(counted.garmentUnits, plain.garmentUnits);
    expect(counted.garmentValue, plain.garmentValue);
    expect(counted.expectedValue, plain.expectedValue);
    expect(counted.expectedProfit, plain.expectedProfit);
    expect(counted.currentProfit, 10000);
    expect(counted.recoveredPercent, 100);
    expect(counted.sizes.single.available, plain.availableUnits);
    expect(counted.sizes.single.reserved, 0);
    expect(counted.sizes.single.sold, 2);

    final shares = garmentsForLotShare(
      lot: liveLot,
      products: store.products,
      openOrders: store.orders,
      closedOrders: store.closedOrders,
      size: 'M',
      countReservedAsSold: true,
    );
    expect(shares.single.available, 6);
    expect(shares.single.reserved, 0);
    expect(shares.single.sold, 2);
    expect(shares.single.detail, '6 sin vender · 2 vendidas');
  });

  test('other-channel sales recover the investment and stay capped at 100', () {
    final lot = testLot(
      cost: 40000,
      quantity: null,
      unitCost: null,
      soldElsewhere: 50000,
    );
    final stats = computeLotStats(
      lot: lot,
      products: const [],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.soldValue, 50000);
    expect(stats.garmentValue, 0);
    expect(stats.expectedValue, 50000);
    expect(stats.recoveryRemainingPercent, 0);
    expect(stats.currentProfit, 10000);
    expect(stats.expectedProfit, 10000);
  });

  test('partial other-channel sales leave the remaining percent', () {
    final lot = testLot(
      cost: 40000,
      quantity: null,
      unitCost: null,
      soldElsewhere: 10000,
    );
    final stats = computeLotStats(
      lot: lot,
      products: const [],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.soldValue, 10000);
    expect(stats.garmentValue, 0);
    expect(stats.expectedValue, 10000);
    expect(stats.recoveryRemainingPercent, 75);
    expect(stats.currentProfit, 0);
    expect(stats.expectedProfit, 0);
  });

  test('closed orders use the sale override instead of list price', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineUnitPrice(order.id, order.lines.first.lineKey, 10000);
    expect(store.closeOrder(order.id), isTrue);

    final stats = store.statsForLot(lot);
    expect(stats.soldUnits, 1);
    expect(stats.availableUnits, 7);
    expect(stats.soldValue, 10000);
    expect(stats.expectedValue, 115000);
    expect(stats.recoveryRemainingPercent, 75);
    expect(store.productById('p1')!.price, 15000);
  });

  test('reserved stock uses the sale override when present', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    store.setLineUnitPrice(order.id, order.lines.first.lineKey, 10000);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final stats = store.statsForLot(store.lotById('l1')!);
    expect(stats.availableUnits, 6);
    expect(stats.reservedUnits, 2);
    expect(stats.soldUnits, 0);
    expect(stats.reservedValue, 20000);
    expect(stats.soldValue, 0);
    expect(stats.expectedValue, 110000);
    expect(stats.recoveryRemainingPercent, 100);
    expect(store.productById('p1')!.price, 15000);
  });

  test('app sales plus other channels cannot push recovery over 100', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(
      id: 'l1',
      cost: 40000,
      quantity: 10,
      unitCost: 4000,
      soldElsewhere: 50000,
    );
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    expect(store.closeOrder(order.id), isTrue);

    final stats = store.statsForLot(store.lotById('l1')!);
    expect(stats.soldValue, 65000);
    expect(stats.garmentValue, 120000);
    expect(stats.expectedValue, 170000);
    expect(stats.recoveryRemainingPercent, 0);
    expect(stats.currentProfit, 25000);
    expect(stats.expectedProfit, 130000);
  });

  test('assigned garments on sale use the offer price', () {
    final stats = computeLotStats(
      lot: testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000),
      products: [
        testProduct(lotId: 'l1', stock: 8, price: 15000, salePrice: 10000),
      ],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.garmentValue, 80000);
    expect(stats.expectedValue, 80000);
  });

  test('closed lot sales keep the charged offer after it ends', () {
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    final live = testProduct(id: 'p1', lotId: 'l1', stock: 7, price: 15000);
    final soldAs = testProduct(
      id: 'p1',
      lotId: 'l1',
      stock: 8,
      price: 15000,
      salePrice: 10000,
    );
    final stats = computeLotStats(
      lot: lot,
      products: [live],
      openOrders: const [],
      closedOrders: [
        DraftOrder(
          id: 'o1',
          orderNumber: 'o1',
          customer: testCustomer(),
          status: OrderStatus.cerrado,
          closedAt: DateTime.utc(2026, 9, 20),
          lines: [
            OrderLine(
              product: soldAs,
              variant: soldAs.variants.first,
              quantity: 1,
            ),
          ],
        ),
      ],
    );
    expect(stats.soldValue, 10000);
    expect(stats.garmentValue, 115000);
    expect(stats.expectedValue, 115000);
  });

  test('size counts add unsold, reserved and sold units of that lot', () {
    final stamp = DateTime.utc(2026, 9, 11);
    final product = Product(
      id: 'p1',
      name: 'Remera',
      sku: 'R-1',
      brand: 'Test',
      price: 15000,
      images: const [],
      lotId: 'l1',
      createdAt: stamp,
      updatedAt: stamp,
      variants: [
        ProductVariant(
          size: 'S',
          color: 'Negro',
          stock: 2,
          layers: [StockLayer(lotId: 'l1', quantity: 2, receivedAt: stamp)],
        ),
        ProductVariant(
          size: 'S',
          color: 'Blanco',
          stock: 1,
          layers: [StockLayer(lotId: 'l1', quantity: 1, receivedAt: stamp)],
        ),
        ProductVariant(
          size: 'M',
          color: 'Negro',
          stock: 3,
          layers: [StockLayer(lotId: 'l1', quantity: 3, receivedAt: stamp)],
        ),
        ProductVariant(
          size: 'L',
          color: 'Negro',
          stock: 1,
          layers: [StockLayer(lotId: 'l1', quantity: 1, receivedAt: stamp)],
        ),
        ProductVariant(
          size: 'XL',
          color: 'Negro',
          stock: 5,
          layers: [StockLayer(lotId: 'l2', quantity: 5, receivedAt: stamp)],
        ),
      ],
    );
    final extra = Product(
      id: 'p2',
      name: 'Buzo',
      sku: 'B-1',
      brand: 'Test',
      price: 20000,
      images: const [],
      lotId: 'l1',
      createdAt: stamp,
      updatedAt: stamp,
      variants: const [ProductVariant(size: 'S', color: 'Negro', stock: 1)],
    );
    final open = DraftOrder(
      id: 'open',
      orderNumber: '1',
      customer: testCustomer(),
      lines: [
        OrderLine(product: product, variant: product.variants[2], quantity: 2),
        OrderLine(product: product, variant: product.variants[3], quantity: 1),
      ],
      stockReservations: [
        StockReservation(
          productId: 'p1',
          size: 'M',
          color: 'Negro',
          quantity: 2,
          allocations: [
            LotAllocation(lotId: 'l1', quantity: 2, receivedAt: stamp),
          ],
        ),
        StockReservation(
          productId: 'p1',
          size: 'L',
          color: 'Negro',
          quantity: 1,
          allocations: [
            LotAllocation(lotId: 'l2', quantity: 1, receivedAt: stamp),
          ],
        ),
      ],
    );
    final soldS = product.variants[0];
    final soldM = product.variants[2];
    final soldL = product.variants[3];
    final soldXxl = const ProductVariant(size: 'XXL', color: 'Negro', stock: 0);
    final closed = DraftOrder(
      id: 'closed',
      orderNumber: '2',
      customer: testCustomer(),
      status: OrderStatus.cerrado,
      closedAt: stamp,
      lines: [
        OrderLine(product: product, variant: soldS, quantity: 1),
        OrderLine(product: product, variant: soldM, quantity: 4),
        OrderLine(
          product: product.copyWith(lotId: 'l1'),
          variant: soldL,
          quantity: 2,
        ),
        OrderLine(product: product, variant: soldXxl, quantity: 2),
      ],
      stockReservations: [
        StockReservation(
          productId: 'p1',
          size: 'S',
          color: 'Negro',
          quantity: 1,
          allocations: [
            LotAllocation(lotId: 'l1', quantity: 1, receivedAt: stamp),
          ],
        ),
        StockReservation(
          productId: 'p1',
          size: 'M',
          color: 'Negro',
          quantity: 4,
          allocations: [
            LotAllocation(lotId: 'l1', quantity: 1, receivedAt: stamp),
            LotAllocation(lotId: 'l2', quantity: 3, receivedAt: stamp),
          ],
        ),
      ],
    );

    final stats = computeLotStats(
      lot: testLot(id: 'l1', cost: 40000, quantity: 20, unitCost: 2000),
      products: [product, extra],
      openOrders: [open],
      closedOrders: [closed],
    );

    expect(stats.sizes.map((size) => size.size), ['S', 'M', 'L', 'XXL']);
    expect(stats.sizes[0].available, 4);
    expect(stats.sizes[0].reserved, 0);
    expect(stats.sizes[0].sold, 1);
    expect(stats.sizes[0].total, 5);
    expect(stats.sizes[1].available, 3);
    expect(stats.sizes[1].reserved, 2);
    expect(stats.sizes[1].sold, 1);
    expect(stats.sizes[2].available, 1);
    expect(stats.sizes[2].reserved, 0);
    expect(stats.sizes[2].sold, 2);
    expect(stats.sizes[3].available, 0);
    expect(stats.sizes[3].reserved, 0);
    expect(stats.sizes[3].sold, 2);
    expect(
      stats.sizes.fold<int>(0, (sum, size) => sum + size.total),
      stats.garmentUnits,
    );

    final other = computeLotStats(
      lot: testLot(id: 'l2', cost: 10000, quantity: 9, unitCost: 1000),
      products: [product, extra],
      openOrders: [open],
      closedOrders: [closed],
    );
    expect(other.sizes.map((size) => size.size), ['M', 'L', 'XL']);
    expect(other.sizes[0].sold, 3);
    expect(other.sizes[0].available, 0);
    expect(other.sizes[0].reserved, 0);
    expect(other.sizes[1].reserved, 1);
    expect(other.sizes[1].available, 0);
    expect(other.sizes[1].sold, 0);
    expect(other.sizes[2].available, 5);
    expect(other.sizes[2].sold, 0);
    expect(other.sizes[2].reserved, 0);
  });

  test('category counts group every unit of the lot', () {
    final stats = computeLotStats(
      lot: testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000),
      products: [
        testProduct(
          id: 'p1',
          lotId: 'l1',
          stock: 3,
          category: ApparelCategory.remeras,
        ),
        testProduct(
          id: 'p2',
          name: 'Pantalón',
          sku: 'P-1',
          lotId: 'l1',
          stock: 2,
          category: ApparelCategory.pantalones,
        ),
      ],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(stats.categories.map((item) => item.category), [
      'Pantalones',
      'Remeras',
    ]);
    expect(stats.categories[0].available, 2);
    expect(stats.categories[0].total, 2);
    expect(stats.categories[1].available, 3);
    expect(stats.categories[1].total, 3);
    expect(
      stats.categories.fold<int>(0, (sum, item) => sum + item.total),
      stats.garmentUnits,
    );
  });

  test('a size or category lists only its garments', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', cost: 40000, quantity: 10, unitCost: 4000);
    await store.upsertLot(lot);
    await store.upsertProduct(
      _shareProduct(
        id: 'p1',
        name: 'Remera',
        sku: 'R-1',
        size: 'S',
        category: ApparelCategory.remeras,
        stock: 3,
      ),
    );
    await store.upsertProduct(
      _shareProduct(
        id: 'p2',
        name: 'Pantalón',
        sku: 'P-1',
        size: 'M',
        category: ApparelCategory.pantalones,
        stock: 2,
      ),
    );
    final remera = store.productById('p1')!;
    final order = await seedTestOrder(store, product: remera);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final sizeShares = _shares(store, size: 'S');
    expect(sizeShares.map((item) => item.product.id), ['p1']);
    expect(sizeShares.single.available, 2);
    expect(sizeShares.single.reserved, 1);
    expect(sizeShares.single.detail, '2 sin vender · 1 reservada');
    expect(_shares(store, size: 'M').map((item) => item.product.id), ['p2']);
    expect(_shares(store, category: 'Remeras').single.product.name, 'Remera');
    expect(
      _shares(store, category: 'Pantalones').single.product.name,
      'Pantalón',
    );
    expect(_shares(store, size: 'L'), isEmpty);
  });

  test('correcting a lot moves the sale that came from that receipt', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(
      testLot(id: 'l1', cost: 40000, quantity: 3, unitCost: 4000),
    );
    await store.upsertLot(
      testLot(
        id: 'l2',
        name: 'Lote correcto',
        cost: 10000,
        quantity: 3,
        unitCost: 1000,
      ),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p1',
        name: 'Remera',
        lotId: 'l1',
        stock: 3,
        price: 15000,
      ),
    );
    final product = store.productById('p1')!;
    final order = store.createOrder(await seedTestCustomer(store));
    expect(store.addToOrder(product, product.variants.first), isTrue);
    expect(store.closeOrder(order.id), isTrue);

    final current = store.productById('p1')!;
    final assignment = Product.assignLots(
      previous: current,
      variants: current.variants,
      addedLotId: 'l2',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 6, 2),
    );
    expect(assignment.movedFromLotId, 'l1');
    await store.upsertProduct(
      current.copyWith(variants: assignment.variants, lotId: assignment.lotId),
    );
    await store.replaceOpenLot(
      productId: 'p1',
      fromLotId: assignment.movedFromLotId!,
      toLotId: assignment.lotId,
    );

    expect(store.closedOrders.single.lines.single.product.lotId, 'l1');
    final previous = store.statsForLot(store.lotById('l1')!);
    final corrected = store.statsForLot(store.lotById('l2')!);
    expect(previous.soldUnits, 0);
    expect(previous.availableUnits, 0);
    expect(previous.categories, isEmpty);
    expect(corrected.soldUnits, 1);
    expect(corrected.availableUnits, 2);
    expect(corrected.categories.single.category, 'Remeras');
    expect(corrected.categories.single.sold, 1);
    expect(corrected.categories.single.available, 2);
    expect(_categoryShares(store, 'l1'), isEmpty);
    final shares = _categoryShares(store, 'l2');
    expect(shares.single.product.id, 'p1');
    expect(shares.single.sold, 1);
    expect(shares.single.available, 2);
  });

  test(
    'restocking a sold-out lot moves that sale to the current lot',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      await store.upsertLot(
        testLot(id: 'l1', cost: 40000, quantity: 2, unitCost: 4000),
      );
      await store.upsertLot(
        testLot(
          id: 'l2',
          name: 'Lote nuevo',
          cost: 10000,
          quantity: 2,
          unitCost: 1000,
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p1',
          name: 'Remera',
          lotId: 'l1',
          stock: 2,
          price: 15000,
        ),
      );
      final product = store.productById('p1')!;
      final order = store.createOrder(await seedTestCustomer(store));
      expect(
        store.addToOrder(product, product.variants.first, quantity: 2),
        isTrue,
      );
      expect(store.closeOrder(order.id), isTrue);
      expect(store.productById('p1')!.stock, 0);
      expect(
        await store.restockProduct(
          productId: 'p1',
          lotId: 'l2',
          quantities: {product.variants.first.key: 2},
        ),
        isTrue,
      );

      final original = store.statsForLot(store.lotById('l1')!);
      final restocked = store.statsForLot(store.lotById('l2')!);
      expect(original.soldUnits, 0);
      expect(original.availableUnits, 0);
      expect(original.categories, isEmpty);
      expect(restocked.soldUnits, 2);
      expect(restocked.availableUnits, 2);
      expect(restocked.categories.single.sold, 2);
      expect(restocked.categories.single.available, 2);
      expect(_categoryShares(store, 'l1'), isEmpty);
      final shares = _categoryShares(store, 'l2');
      expect(shares.single.sold, 2);
      expect(shares.single.available, 2);
    },
  );

  test('transport expense raises cost, profit base and unit price', () {
    final lot = testLot(
      id: 'l1',
      cost: 40000,
      quantity: 10,
      unitCost: 4000,
    ).copyWith(transportExpense: 8000);
    final stats = computeLotStats(
      lot: lot,
      products: [testProduct(lotId: 'l1', stock: 8, price: 15000)],
      openOrders: const [],
      closedOrders: const [],
    );
    expect(lot.cost, 40000);
    expect(lot.unitCost, 4000);
    expect(stats.unitPrice, 4800);
    expect(stats.expectedValue, 120000);
    expect(stats.expectedProfit, 72000);
    expect(stats.currentProfit, 0);
    expect(stats.recoveryRemainingPercent, 100);
  });
}

Product _shareProduct({
  required String id,
  required String name,
  required String sku,
  required String size,
  required ApparelCategory category,
  required int stock,
}) {
  final stamp = DateTime.utc(2026, 9, 11);
  return Product(
    id: id,
    name: name,
    sku: sku,
    category: category,
    brand: 'Test',
    price: 15000,
    images: const [],
    lotId: 'l1',
    createdAt: stamp,
    updatedAt: stamp,
    variants: [
      ProductVariant(
        size: size,
        color: 'Negro',
        colorHex: '#1E1E1E',
        stock: stock,
      ),
    ],
  );
}

List<LotGarmentShare> _shares(
  AppStore store, {
  String? size,
  String? category,
}) {
  return garmentsForLotShare(
    lot: store.lotById('l1')!,
    products: store.products,
    openOrders: store.orders,
    closedOrders: store.closedOrders,
    size: size,
    category: category,
  );
}

List<LotGarmentShare> _categoryShares(AppStore store, String lotId) {
  return garmentsForLotShare(
    lot: store.lotById(lotId)!,
    products: store.products,
    openOrders: store.orders,
    closedOrders: store.closedOrders,
    category: 'Remeras',
  );
}
