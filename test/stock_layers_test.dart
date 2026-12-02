import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/lot_stats.dart';
import 'package:store_app/models/order.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/models/stock_layer.dart';

import 'fakes/catalog_harness.dart';

void main() {
  test('a garment without layers keeps its lot on the current stock', () {
    final product = Product.fromMap('p1', {
      'name': 'Remera',
      'sku': 'RM-1',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'stock': 4},
      ],
      'lotId': 'l1',
      'createdAt': DateTime.utc(2026, 1, 1).toIso8601String(),
      'updatedAt': DateTime.utc(2026, 1, 1).toIso8601String(),
    });

    expect(product.lotId, 'l1');
    expect(product.unitsInLot('l1'), 4);
    expect(product.variants.single.layers.single.quantity, 4);
    expect(product.toMap()['lotId'], 'l1');

    final again = Product.fromMap(product.id, product.toMap());
    expect(again.unitsInLot('l1'), 4);
    expect(again.variants.single.layers.single.lotId, 'l1');
  });

  test('restock adds a second lot and sales take the oldest first', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(
      testLot(id: 'l1', name: 'Lote A', cost: 20000, quantity: 2),
    );
    await store.upsertLot(
      testLot(id: 'l2', name: 'Lote B', cost: 45000, quantity: 3),
    );
    await store.upsertProduct(
      testProduct(id: 'p1', lotId: 'l1', stock: 2, price: 15000),
    );

    expect(
      await store.restockProduct(
        productId: 'p1',
        lotId: 'l2',
        quantities: const {'M|Negro': 3},
      ),
      isTrue,
    );

    final restocked = store.productById('p1')!;
    expect(restocked.stock, 5);
    expect(restocked.unitsInLot('l1'), 2);
    expect(restocked.unitsInLot('l2'), 3);
    expect(restocked.lotId, 'l1');

    final order = await seedTestOrder(store, product: restocked);
    store.setLineQty(order.id, order.lines.single.lineKey, 4);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final reserved = store.productById('p1')!;
    expect(reserved.unitsInLot('l1'), 0);
    expect(reserved.unitsInLot('l2'), 1);
    expect(reserved.stock, 1);
    expect(
      order.stockReservations.single.allocations.map(
        (allocation) => (allocation.lotId, allocation.quantity),
      ),
      [('l1', 2), ('l2', 2)],
    );

    final reservedA = store.statsForLot(store.lotById('l1')!);
    final reservedB = store.statsForLot(store.lotById('l2')!);
    expect(reservedA.availableUnits, 0);
    expect(reservedA.reservedUnits, 0);
    expect(reservedA.reservedValue, 0);
    expect(reservedB.availableUnits, 1);
    expect(reservedB.reservedUnits, 4);
    expect(reservedB.reservedValue, 60000);

    store.setLineQty(order.id, order.lines.single.lineKey, 1);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    final returned = store.productById('p1')!;
    expect(returned.unitsInLot('l1'), 1);
    expect(returned.unitsInLot('l2'), 3);
    expect(order.stockReservations.single.allocations.single.lotId, 'l1');

    expect(store.resetOrderStock(order.id), isTrue);
    final restored = store.productById('p1')!;
    expect(restored.unitsInLot('l1'), 2);
    expect(restored.unitsInLot('l2'), 3);
    expect(restored.stock, 5);
  });

  test(
    'restocking the same lot merges while an exhausted lot starts over',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      await store.upsertProduct(testProduct(id: 'p1', lotId: 'l1', stock: 2));

      expect(
        await store.restockProduct(
          productId: 'p1',
          lotId: 'l1',
          quantities: const {'M|Negro': 2},
        ),
        isTrue,
      );
      expect(store.productById('p1')!.variants.single.layers, hasLength(1));
      expect(store.productById('p1')!.unitsInLot('l1'), 4);

      expect(
        await store.restockProduct(
          productId: 'p1',
          lotId: 'l2',
          quantities: const {'M|Negro': 3},
        ),
        isTrue,
      );
      store.updateVariantStock('p1', 'M', 'Negro', stock: 3);
      expect(store.productById('p1')!.unitsInLot('l1'), 0);
      expect(store.productById('p1')!.unitsInLot('l2'), 3);

      expect(
        await store.restockProduct(
          productId: 'p1',
          lotId: 'l1',
          quantities: const {'M|Negro': 2},
        ),
        isTrue,
      );
      final layers = store.productById('p1')!.variants.single.layers;
      expect(layers.map((layer) => layer.lotId), ['l2', 'l1']);
      expect(layers.map((layer) => layer.quantity), [3, 2]);
    },
  );

  test('saving extra units does not move the units already on a lot', () {
    final created = DateTime.utc(2026, 3, 1);
    final current = testProduct(
      id: 'p1',
      lotId: 'l1',
      stock: 4,
      createdAt: created,
    );
    final increased = current.variants.single.copyWith(stock: 6);
    final assignment = Product.assignLots(
      previous: current,
      variants: [increased],
      addedLotId: 'l2',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 4, 1),
    );

    expect(assignment.needsLot, isFalse);
    expect(assignment.lotId, 'l1');
    expect(assignment.variants.single.stock, 6);
    final layers = assignment.variants.single.layers;
    expect(layers.map((layer) => (layer.lotId, layer.quantity)), [
      ('l1', 4),
      ('l2', 2),
    ]);
  });

  test('an edit without a lot adds the new units to the latest lot', () {
    final current = testProduct(lotId: 'l1', stock: 4);
    final assignment = Product.assignLots(
      previous: current,
      variants: [current.variants.single.copyWith(stock: 6)],
      addedLotId: null,
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 4, 1),
    );
    expect(assignment.needsLot, isFalse);
    expect(assignment.variants.single.stock, 6);
    expect(
      assignment.variants.single.layers.map(
        (layer) => (layer.lotId, layer.quantity),
      ),
      [('l1', 6)],
    );
  });

  test('restock without a lot adds units to the latest lot', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'p1', lotId: 'l1', stock: 2));

    expect(
      await store.restockProduct(
        productId: 'p1',
        quantities: const {'M|Negro': 3},
      ),
      isTrue,
    );

    final product = store.productById('p1')!;
    expect(product.stock, 5);
    expect(product.unitsInLot('l1'), 5);
    expect(product.lotId, 'l1');
  });

  test('restock without any lot still increases stock', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'p1', stock: 2));

    expect(
      await store.restockProduct(
        productId: 'p1',
        quantities: const {'M|Negro': 1},
      ),
      isTrue,
    );

    expect(store.productById('p1')!.stock, 3);
  });

  test('lowering stock consumes the oldest lot', () {
    final created = DateTime.utc(2026, 3, 1);
    final current = testProduct(lotId: 'l1', stock: 2, createdAt: created);
    final withSecond = Product.assignLots(
      previous: current,
      variants: [current.variants.single.copyWith(stock: 5)],
      addedLotId: 'l2',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 4, 1),
    );
    final previous = current.copyWith(
      variants: withSecond.variants,
      lotId: withSecond.lotId,
    );
    final lowered = Product.assignLots(
      previous: previous,
      variants: [previous.variants.single.copyWith(stock: 2)],
      addedLotId: null,
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 5, 1),
    );

    expect(lowered.needsLot, isFalse);
    expect(lowered.variants.single.layers.map((layer) => layer.lotId), ['l2']);
    expect(lowered.variants.single.stock, 2);
    expect(lowered.lotId, 'l2');
  });

  test('someone who cannot assign lots adds units to the latest lot', () {
    final current = testProduct(
      lotId: 'l1',
      stock: 2,
      createdAt: DateTime.utc(2026, 3, 1),
    );
    final withSecond = Product.assignLots(
      previous: current,
      variants: [current.variants.single.copyWith(stock: 5)],
      addedLotId: 'l2',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 4, 1),
    );
    final previous = current.copyWith(
      variants: withSecond.variants,
      lotId: withSecond.lotId,
    );
    final added = Product.assignLots(
      previous: previous,
      variants: [previous.variants.single.copyWith(stock: 6)],
      addedLotId: 'l9',
      canAssignLot: false,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 5, 1),
    );

    expect(added.needsLot, isFalse);
    expect(
      added.variants.single.layers.map(
        (layer) => (layer.lotId, layer.quantity),
      ),
      [('l1', 2), ('l2', 4)],
    );
  });

  test('a sale follows the lot the garment is assigned to now', () {
    final live = testProduct(id: 'p1', lotId: 'l2', stock: 4, price: 15000);
    final soldAs = testProduct(id: 'p1', lotId: 'l1', stock: 1, price: 15000);
    final closed = DraftOrder(
      id: 'o1',
      orderNumber: 'o1',
      customer: testCustomer(),
      status: OrderStatus.cerrado,
      closedAt: DateTime.utc(2026, 9, 20),
      lines: [
        OrderLine(product: soldAs, variant: soldAs.variants.first, quantity: 1),
      ],
    );

    final first = computeLotStats(
      lot: testLot(id: 'l1', cost: 10000, quantity: 2, unitCost: 5000),
      products: [live],
      openOrders: const [],
      closedOrders: [closed],
    );
    final second = computeLotStats(
      lot: testLot(id: 'l2', cost: 20000, quantity: 4, unitCost: 5000),
      products: [live],
      openOrders: const [],
      closedOrders: [closed],
    );

    expect(first.soldUnits, 0);
    expect(first.soldValue, 0);
    expect(first.availableUnits, 0);
    expect(first.categories, isEmpty);
    expect(second.soldUnits, 1);
    expect(second.soldValue, 15000);
    expect(second.availableUnits, 4);
    expect(second.categories.single.category, 'Remeras');
    expect(second.categories.single.sold, 1);
  });

  test('editing without a stock change moves units onto the chosen lot', () {
    final received = DateTime.utc(2026, 2, 2);
    final current = _productOnLots(layers: [('l1', 4, received)]);
    final assignment = Product.assignLots(
      previous: current,
      variants: current.variants,
      addedLotId: 'l2',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 6, 1),
    );

    expect(assignment.needsLot, isFalse);
    expect(assignment.lotChangeBlocked, isFalse);
    expect(assignment.movedFromLotId, 'l1');
    expect(assignment.lotId, 'l2');
    expect(assignment.variants.single.stock, 4);
    final layer = assignment.variants.single.layers.single;
    expect(layer.lotId, 'l2');
    expect(layer.quantity, 4);
    expect(layer.receivedAt, received);
  });

  test('a lot change is blocked when units are already on several lots', () {
    final current = _productOnLots(
      layers: [
        ('l1', 2, DateTime.utc(2026, 3, 1)),
        ('l2', 3, DateTime.utc(2026, 4, 1)),
      ],
    );
    final assignment = Product.assignLots(
      previous: current,
      variants: current.variants,
      addedLotId: 'l3',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 6, 1),
    );

    expect(assignment.lotChangeBlocked, isTrue);
    expect(assignment.movedFromLotId, isNull);
    expect(assignment.lotId, 'l1');
    expect(assignment.variants.single.layers.map((layer) => layer.lotId), [
      'l1',
      'l2',
    ]);
  });

  test('keeping the current lot still saves a garment on several lots', () {
    final current = _productOnLots(
      layers: [
        ('l1', 2, DateTime.utc(2026, 3, 1)),
        ('l2', 3, DateTime.utc(2026, 4, 1)),
      ],
    );
    final assignment = Product.assignLots(
      previous: current,
      variants: current.variants,
      addedLotId: 'l1',
      canAssignLot: true,
      isEditing: true,
      receivedAt: DateTime.utc(2026, 6, 1),
    );

    expect(assignment.lotChangeBlocked, isFalse);
    expect(
      assignment.variants.single.layers.map(
        (layer) => (layer.lotId, layer.quantity),
      ),
      [('l1', 2), ('l2', 3)],
    );
  });

  test(
    'moving a lot retargets open reservations and leaves closed sales',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      await store.upsertProduct(testProduct(id: 'p1', lotId: 'l1', stock: 6));
      final live = store.productById('p1')!;

      final open = store.createOrder(await seedTestCustomer(store));
      store.addToOrder(live, live.variants.first);
      expect(store.saveOrderStock(open.id), SaveStockResult.saved);

      final draft = store.createOrder(
        await seedTestCustomer(
          store,
          customer: testCustomer(id: 'c-draft', name: 'Borrador'),
        ),
      );
      store.addToOrder(
        store.productById('p1')!,
        store.productById('p1')!.variants.first,
      );

      final closed = store.createOrder(
        await seedTestCustomer(
          store,
          customer: testCustomer(id: 'c-closed', name: 'Cerrado'),
        ),
      );
      store.addToOrder(
        store.productById('p1')!,
        store.productById('p1')!.variants.first,
      );
      expect(store.closeOrder(closed.id), isTrue);

      final current = store.productById('p1')!;
      final assignment = Product.assignLots(
        previous: current,
        variants: current.variants,
        addedLotId: 'l2',
        canAssignLot: true,
        isEditing: true,
        receivedAt: DateTime.utc(2026, 6, 1),
      );
      expect(assignment.lotChangeBlocked, isFalse);
      expect(assignment.movedFromLotId, 'l1');
      await store.upsertProduct(
        current.copyWith(
          variants: assignment.variants,
          lotId: assignment.lotId,
        ),
      );
      await store.replaceOpenLot(
        productId: 'p1',
        fromLotId: assignment.movedFromLotId!,
        toLotId: assignment.lotId,
      );

      final saved = store.productById('p1')!;
      expect(saved.lotId, 'l2');
      expect(saved.unitsInLot('l1'), 0);
      expect(saved.unitsInLot('l2'), saved.stock);
      expect(
        store
            .orderById(open.id)!
            .stockReservations
            .single
            .allocations
            .single
            .lotId,
        'l2',
      );
      expect(store.orderById(draft.id)!.lines.single.product.lotId, 'l2');
      expect(store.orderById(draft.id)!.stockReservations, isEmpty);
      expect(store.closedOrders.single.lines.single.product.lotId, 'l1');
    },
  );
}

Product _productOnLots({
  required List<(String, int, DateTime)> layers,
  String lotId = 'l1',
}) {
  final stock = layers.fold<int>(0, (sum, layer) => sum + layer.$2);
  return testProduct(id: 'p1', lotId: lotId, stock: stock).copyWith(
    variants: [
      ProductVariant(
        size: 'M',
        color: 'Negro',
        colorHex: '#1E1E1E',
        stock: stock,
        layers: [
          for (final layer in layers)
            StockLayer(
              lotId: layer.$1,
              quantity: layer.$2,
              receivedAt: layer.$3,
            ),
        ],
      ),
    ],
  );
}
