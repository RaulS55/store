import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/session_store.dart';
import 'package:store_app/models/company_role.dart';
import 'package:store_app/models/lot.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/routing/app_router.dart';
import 'package:store_app/theme/app_theme.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/session_harness.dart';

void _setPhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app({
  required AppStore store,
  required SessionStore session,
  required GoRouter router,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: store),
      ChangeNotifierProvider.value(value: session),
    ],
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
}

void main() {
  testWidgets('employee more page hides Lotes', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInMemberSession(role: CompanyRole.employee);
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/mas');
    await tester.pumpAndSettle();

    expect(find.text('Lotes'), findsNothing);
    expect(find.text('Clientes'), findsOneWidget);
  });

  testWidgets('owner more page shows Lotes', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/mas');
    await tester.pumpAndSettle();

    expect(find.text('Lotes'), findsOneWidget);
  });

  testWidgets('employee is redirected away from /lotes', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInMemberSession(role: CompanyRole.employee);
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('Nuevo lote'), findsNothing);
    expect(router.state.uri.path, '/');
  });

  testWidgets('owner lots page shows investment figures', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(name: 'Lote feria'));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('11/09/2026'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('recuperado del gasto'), findsOneWidget);
    expect(find.text('Precio del lote'), findsNothing);

    await tester.tap(find.text('Lote feria'));
    await tester.pumpAndSettle();

    expect(find.text('Precio del lote'), findsOneWidget);
    expect(find.text('Precio unitario'), findsOneWidget);
    expect(find.text('Cantidad de unidades'), findsOneWidget);
    expect(find.text('0 prendas'), findsOneWidget);
    expect(find.text('Recaudación total'), findsOneWidget);
    expect(find.text('Vendidas'), findsOneWidget);
    expect(find.text('Sin vender'), findsOneWidget);
    expect(find.text('Reservadas'), findsOneWidget);
    expect(find.text('Total vendido'), findsOneWidget);
    expect(find.text('Total reservado'), findsOneWidget);
    expect(find.text('Total esperado'), findsOneWidget);
    expect(find.text('Recuperado'), findsOneWidget);
    expect(find.text('Ganancia'), findsNothing);
    expect(find.text('0%'), findsNWidgets(5));
    expect(find.text('Ganancia actual'), findsOneWidget);
    expect(find.text('Ganancia esperada'), findsOneWidget);
    expect(find.text('Vendido en otro medio'), findsNothing);
  });

  testWidgets('lot products button opens that lot and a product', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertProduct(
      testProduct(id: 'p1', name: 'Remera del lote', lotId: 'l1'),
    );
    await store.upsertProduct(
      testProduct(id: 'p2', name: 'Otra prenda', sku: 'O-1', lotId: 'l2'),
    );
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes/l1');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('lot-products')));
    await tester.pumpAndSettle();

    expect(find.text('Prendas del lote'), findsOneWidget);
    expect(find.text('Remera del lote'), findsOneWidget);
    expect(find.text('Otra prenda'), findsNothing);

    await tester.tap(find.text('Remera del lote'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/producto/p1');
    expect(find.text('Remera del lote'), findsOneWidget);
  });

  testWidgets('owner lots page shows other-channel sales when present', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(name: 'Lote feria', soldElsewhere: 50000));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lote feria'));
    await tester.pumpAndSettle();

    expect(find.text('Vendido en otro medio'), findsOneWidget);
    expect(find.text('Ganancia actual'), findsOneWidget);
    expect(find.text('Recuperado'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Ganancia'), findsOneWidget);
    expect(find.text('\$10.000'), findsNWidgets(3));
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('new lot form starts on today and saves that date', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-lot')));
    await tester.pumpAndSettle();

    final today = DateTime.now();
    final label = formatLotDay(DateTime(today.year, today.month, today.day));
    expect(find.text(label), findsOneWidget);
    expect(find.text('Fecha'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lot-date')));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del lote'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text(label), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('lot-cost')), '40000');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('save-lot')));
    await tester.tap(find.byKey(const ValueKey('save-lot')));
    await tester.pumpAndSettle();

    expect(store.lots, hasLength(1));
    expect(store.lots.single.dateLabel, label);
    expect(find.text(label), findsOneWidget);
  });

  testWidgets('new lot form derives unit price from lot price and quantity', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-lot')));
    await tester.pumpAndSettle();

    expect(find.text('Precio de lote'), findsOneWidget);
    expect(find.text('Precio de costo'), findsNothing);
    final unitField = tester.widget<TextField>(
      find.byKey(const ValueKey('lot-unit-cost')),
    );
    expect(unitField.readOnly, isTrue);

    await tester.enterText(find.byKey(const ValueKey('lot-cost')), '40000');
    await tester.enterText(find.byKey(const ValueKey('lot-quantity')), '10');
    await tester.pump();
    expect(unitField.controller?.text, '4.000');

    await tester.enterText(find.byKey(const ValueKey('lot-quantity')), '8');
    await tester.pump();
    final costField = tester.widget<TextField>(
      find.byKey(const ValueKey('lot-cost')),
    );
    expect(costField.controller?.text, '40.000');
    expect(unitField.controller?.text, '5.000');

    await tester.ensureVisible(find.byKey(const ValueKey('save-lot')));
    await tester.tap(find.byKey(const ValueKey('save-lot')));
    await tester.pumpAndSettle();

    expect(store.lots, hasLength(1));
    expect(store.lots.single.cost, 40000);
    expect(store.lots.single.quantity, 8);
    expect(store.lots.single.unitCost, 5000);
    expect(store.lots.single.byWeight, isFalse);
  });

  testWidgets('new lot form can be saved by kilos instead of units', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-lot')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Por kilo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lot-quantity')), findsNothing);
    expect(find.text('Precio por kilo'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('lot-cost')), '125000');
    await tester.enterText(find.byKey(const ValueKey('lot-weight')), '12,5');
    await tester.pump();
    final unitField = tester.widget<TextField>(
      find.byKey(const ValueKey('lot-unit-cost')),
    );
    expect(unitField.controller?.text, '10.000');

    await tester.ensureVisible(find.byKey(const ValueKey('save-lot')));
    await tester.tap(find.byKey(const ValueKey('save-lot')));
    await tester.pumpAndSettle();

    expect(store.lots, hasLength(1));
    expect(store.lots.single.byWeight, isTrue);
    expect(store.lots.single.weightKg, 12.5);
    expect(store.lots.single.quantity, isNull);
    expect(store.lots.single.unitCost, 10000);
  });

  testWidgets('administrator lots page hides money stats', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(name: 'Lote feria'));
    final session = await signedInMemberSession(
      role: CompanyRole.administrator,
    );
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('Nuevo lote'), findsOneWidget);
    expect(find.text('recuperado del gasto'), findsNothing);
    expect(find.text('0%'), findsNothing);
    expect(find.text('Precio del lote'), findsNothing);

    await tester.tap(find.text('Lote feria'));
    await tester.pumpAndSettle();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('Precio del lote'), findsNothing);
    expect(find.text('Precio unitario'), findsNothing);
    expect(find.text('Cantidad de unidades'), findsNothing);
    expect(find.text('Recaudación total'), findsNothing);
    expect(find.text('Vendidas'), findsNothing);
    expect(find.text('Total vendido'), findsNothing);
    expect(find.text('Ganancia actual'), findsNothing);
    expect(find.text('Ganancia esperada'), findsNothing);
    expect(find.text('Recuperado'), findsNothing);
    expect(find.text('Recaudado'), findsNothing);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('lots search filters by name and date', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertLot(
      testLot(
        id: 'l2',
        name: 'Lote depósito',
        createdAt: DateTime.utc(2026, 3, 2),
      ),
    );
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('Lote depósito'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('lots-search')), 'feria');
    await tester.pump();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('Lote depósito'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('lots-search')), '02/03');
    await tester.pump();

    expect(find.text('Lote feria'), findsNothing);
    expect(find.text('Lote depósito'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('lots-search')), 'xyz');
    await tester.pump();

    expect(find.text('No encontramos lotes'), findsOneWidget);
  });

  testWidgets('lot shows garment counts by size', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    final stamp = DateTime.utc(2026, 9, 11);
    await store.upsertProduct(
      Product(
        id: 'p1',
        name: 'Remera',
        sku: 'R-1',
        brand: 'Test',
        price: 15000,
        images: const [],
        lotId: 'l1',
        createdAt: stamp,
        updatedAt: stamp,
        variants: const [
          ProductVariant(
            size: 'S',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 3,
          ),
          ProductVariant(
            size: 'M',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 2,
          ),
        ],
      ),
    );
    final product = store.productById('p1')!;
    final customer = await seedTestCustomer(store);
    final order = store.createOrder(customer);
    expect(store.addToOrder(product, product.variants.first), isTrue);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);

    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('Lote feria'), findsOneWidget);
    expect(find.text('Talles'), findsNothing);
    expect(find.text('2 sin vender · 1 reservada · 0 vendidas'), findsNothing);

    await tester.tap(find.text('Lote feria'));
    await tester.pumpAndSettle();

    expect(find.text('Talles'), findsOneWidget);
    expect(find.text('Categorías'), findsNothing);
    expect(find.text('S'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('2 sin vender · 1 reservada · 0 vendidas'), findsNothing);
    final table = find.byKey(const ValueKey('lot-size-table'));
    expect(
      find.descendant(of: table, matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('2')),
      findsNWidgets(3),
    );
    expect(
      find.descendant(of: table, matching: find.text('60%')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('40%')),
      findsOneWidget,
    );
    expect(find.text('Sin vender'), findsNWidgets(2));
    expect(find.text('Reservadas'), findsNWidgets(2));
    expect(find.text('Vendidas'), findsNWidgets(2));
  });

  testWidgets('owner lot detail splits sold reserved and unsold', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    final lot = testLot(id: 'l1', name: 'Lote feria');
    await store.upsertLot(lot);
    final product = testProduct(id: 'p1', lotId: 'l1', stock: 8, price: 15000);
    await store.upsertProduct(product);
    final order = await seedTestOrder(store, product: product);
    store.setLineQty(order.id, order.lines.first.lineKey, 2);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    final buyer = await seedTestCustomer(
      store,
      customer: testCustomer(id: 'c-sold', name: 'Ana'),
    );
    final closed = store.createOrder(buyer);
    final live = store.productById('p1')!;
    expect(store.addToOrder(live, live.variants.first), isTrue);
    expect(store.closeOrder(closed.id), isTrue);

    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes');
    await tester.pumpAndSettle();

    expect(find.text('37,5%'), findsOneWidget);
    expect(find.text('recuperado del gasto'), findsOneWidget);

    await tester.tap(find.text('Lote feria'));
    await tester.pumpAndSettle();

    expect(find.text('37,5%'), findsOneWidget);
    expect(find.text('12,5%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('62,5%'), findsOneWidget);
    final shares = tester.widget<Row>(
      find.byKey(const ValueKey('lot-share-bar-row')),
    );
    expect(shares.children.whereType<Expanded>().map((part) => part.flex), [
      1,
      2,
      5,
    ]);
    final barWidth = tester
        .getSize(find.byKey(const ValueKey('lot-share-bar')))
        .width;
    final colors = find.descendant(
      of: find.byKey(const ValueKey('lot-share-bar-row')),
      matching: find.byType(ColoredBox),
    );
    expect(tester.getSize(colors.at(0)).height, 12);
    expect(tester.getSize(colors.at(0)).width, closeTo(barWidth * 1 / 8, 1));
    expect(tester.getSize(colors.at(1)).width, closeTo(barWidth * 2 / 8, 1));
    expect(tester.getSize(colors.at(2)).width, closeTo(barWidth * 5 / 8, 1));
    expect(find.text('\$15.000'), findsNWidgets(2));
    expect(find.text('\$30.000'), findsNWidgets(2));
    expect(find.text('\$75.000'), findsOneWidget);
    expect(find.text('Talles'), findsNothing);
    expect(find.text('Categorías'), findsNothing);
  });

  testWidgets('lot shows categories only when there is more than one', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertProduct(
      testProduct(
        id: 'p1',
        name: 'Remera',
        sku: 'R-1',
        lotId: 'l1',
        stock: 3,
        category: ApparelCategory.remeras,
      ),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p2',
        name: 'Pantalón',
        sku: 'P-1',
        lotId: 'l1',
        stock: 2,
        category: ApparelCategory.pantalones,
      ),
    );

    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes/l1');
    await tester.pumpAndSettle();

    expect(find.text('Talles'), findsNothing);
    expect(find.text('Categorías'), findsOneWidget);
    expect(find.text('Remeras'), findsOneWidget);
    expect(find.text('Pantalones'), findsOneWidget);
    final table = find.byKey(const ValueKey('lot-category-table'));
    expect(
      find.descendant(of: table, matching: find.text('60%')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('40%')),
      findsOneWidget,
    );
    expect(_categoryOrder(tester), ['Pantalones', 'Remeras']);

    await tester.tap(find.text('%'));
    await tester.pump();
    expect(_categoryOrder(tester), ['Remeras', 'Pantalones']);

    await tester.tap(find.text('%'));
    await tester.pump();
    expect(_categoryOrder(tester), ['Pantalones', 'Remeras']);
  });

  testWidgets('tapping a size or category lists its garments', (tester) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    final stamp = DateTime.utc(2026, 9, 11);
    await store.upsertProduct(
      Product(
        id: 'p1',
        name: 'Remera básica',
        sku: 'R-1',
        category: ApparelCategory.remeras,
        brand: 'Test',
        price: 15000,
        images: const [],
        lotId: 'l1',
        createdAt: stamp,
        updatedAt: stamp,
        variants: const [
          ProductVariant(
            size: 'S',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 3,
          ),
        ],
      ),
    );
    await store.upsertProduct(
      Product(
        id: 'p2',
        name: 'Jean azul',
        sku: 'P-1',
        category: ApparelCategory.pantalones,
        brand: 'Test',
        price: 20000,
        images: const [],
        lotId: 'l1',
        createdAt: stamp,
        updatedAt: stamp,
        variants: const [
          ProductVariant(
            size: 'M',
            color: 'Azul',
            colorHex: '#1E3A8A',
            stock: 2,
          ),
        ],
      ),
    );

    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/lotes/l1');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('S'));
    await tester.tap(find.text('S'));
    await tester.pumpAndSettle();

    expect(find.text('Talle S'), findsOneWidget);
    expect(find.text('Remera básica'), findsOneWidget);
    expect(find.text('3 sin vender'), findsOneWidget);
    expect(find.text('Jean azul'), findsNothing);

    await tester.tap(find.text('Remera básica'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/producto/p1');

    router.go('/lotes/l1');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Pantalones'));
    await tester.tap(find.text('Pantalones'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lot-share-sheet')), findsOneWidget);
    expect(find.text('Jean azul'), findsOneWidget);
    expect(find.text('2 sin vender'), findsOneWidget);
    expect(find.text('Remera básica'), findsNothing);
  });
}

List<String> _categoryOrder(WidgetTester tester) {
  return tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('lot-category-table')),
          matching: find.byType(Text),
        ),
      )
      .map((text) => text.data ?? '')
      .where((text) => text == 'Remeras' || text == 'Pantalones')
      .toList();
}
