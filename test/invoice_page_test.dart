import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/session_store.dart';
import 'package:store_app/features/order/invoice_page.dart';
import 'package:store_app/features/order/order_actions.dart';
import 'package:store_app/models/order.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/routing/app_router.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/session_harness.dart';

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
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('closed order shows the billing summary', (tester) async {
    final store = AppStore();
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    final closed = store.closedOrders.first;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: closed.id)),
      ),
    );

    expect(find.text('Factura'), findsOneWidget);
    expect(find.textContaining('RESUMEN DE FACTURA'), findsOneWidget);
    expect(find.textContaining('by MODA STOCK'), findsOneWidget);
    expect(find.text('Total a facturar'), findsOneWidget);
    expect(find.text(closed.orderNumber), findsOneWidget);
    expect(find.text('Cliente'), findsNothing);
    expect(find.text(closed.customer.name), findsNothing);
    expect(find.byKey(const ValueKey('share-order')), findsOneWidget);
    expect(find.byKey(const ValueKey('download-invoice')), findsOneWidget);
    expect(find.text('Descargar factura'), findsNothing);
    expect(find.text('Cerrar pedido'), findsNothing);
    expect(find.text('Reabrir pedido'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'WhatsApp'), findsOneWidget);
    expect(
      tester.getCenter(find.widgetWithText(FilledButton, 'WhatsApp')).dx,
      greaterThan(tester.getCenter(find.text('Reabrir pedido')).dx),
    );
    expect(find.text('Volver al cliente'), findsNothing);
    expect(find.textContaining('IVA ('), findsNothing);
    expect(find.text('Subtotal'), findsNothing);
    expect(find.text('CUIT'), findsOneWidget);
    expect(find.text('Condición'), findsOneWidget);
    expect(find.text('TST-0001 - REMERA TEST'), findsOneWidget);
  });

  testWidgets('invoice shows the customer name when the setting is on', (
    tester,
  ) async {
    final store = AppStore();
    store.setIncludeCustomerNameInInvoice(true);
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    final closed = store.closedOrders.first;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: closed.id)),
      ),
    );

    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text(closed.customer.name), findsOneWidget);
  });

  testWidgets('invoice heading uses the business name', (tester) async {
    final store = AppStore();
    addTearDown(store.dispose);
    final session = await signedInOwnerSession(companyName: 'Casa Norte');
    addTearDown(session.dispose);
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    String? sharedName;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: session),
        ],
        child: MaterialApp(
          home: InvoicePage(
            orderId: order.id,
            shareInvoice:
                (
                  value, {
                  includeProductCode,
                  includeCustomerName,
                  businessName,
                  sharePositionOrigin,
                  view,
                  dollarRate,
                  liveOf,
                }) async {
                  sharedName = businessName;
                  return true;
                },
          ),
        ),
      ),
    );

    expect(find.text('CASA NORTE'), findsOneWidget);
    expect(find.text('MODA STOCK'), findsNothing);
    expect(find.textContaining('RESUMEN DE FACTURA'), findsOneWidget);
    expect(find.textContaining('by MODA STOCK'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('share-order')));
    await tester.pump();
    expect(sharedName, 'Casa Norte');
  });

  testWidgets('open invoice shows the loaded deposit', (tester) async {
    final store = AppStore();
    addTearDown(store.dispose);
    final order = await seedTestOrder(store);
    expect(store.setOrderSena(order.id, 2500), isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: order.id)),
      ),
    );

    expect(find.text('Facturar pedido'), findsOneWidget);
    expect(find.text('Seña'), findsOneWidget);
    expect(find.text('Restante'), findsOneWidget);
    expect(find.text(r'$2.500,00'), findsOneWidget);
    expect(find.text(r'$7.500,00'), findsOneWidget);
  });

  testWidgets('invoice lists partial payments with the deposit', (
    tester,
  ) async {
    final store = AppStore();
    addTearDown(store.dispose);
    final order = await seedTestOrder(store);
    expect(store.setOrderSena(order.id, 2500), isTrue);
    expect(
      store.setOrderPayments(order.id, [
        OrderPayment(amount: 1000, createdAt: DateTime.utc(2026, 10, 1)),
      ]),
      isTrue,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: order.id)),
      ),
    );

    expect(find.text('Seña'), findsOneWidget);
    expect(find.text('Pago'), findsOneWidget);
    expect(find.text('Restante'), findsOneWidget);
    expect(find.text(r'$1.000,00'), findsOneWidget);
    expect(find.text(r'$6.500,00'), findsOneWidget);
  });

  testWidgets('invoice groups variants of the same product', (tester) async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(
      testProduct().copyWith(
        variants: const [
          ProductVariant(
            size: 'M',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 10,
          ),
          ProductVariant(
            size: 'L',
            color: 'Rojo',
            colorHex: '#C62828',
            stock: 10,
          ),
        ],
      ),
    );
    final product = store.productById('p-test')!;
    final customer = await seedTestCustomer(store);
    final order = store.createOrder(customer);
    store.addToOrder(product, product.variants[0], quantity: 2);
    store.addToOrder(product, product.variants[1]);
    expect(store.closeOrder(order.id), isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: order.id)),
      ),
    );

    expect(find.text('TST-0001 - REMERA TEST'), findsOneWidget);
    expect(find.text('Remeras · Talle M · Negro ×2'), findsOneWidget);
    expect(find.text('Remeras · Talle L · Rojo'), findsOneWidget);
    expect(find.textContaining('TST-0001-M-NEGRO'), findsNothing);
    expect(find.textContaining('TST-0001-L-ROJO'), findsNothing);
    expect(find.text(r'$10.000,00'), findsOneWidget);
    expect(find.text(r'$30.000,00'), findsWidgets);
    expect(find.text('Remeras · Talle M · Negro'), findsNothing);
  });

  testWidgets('invoice hides empty tax fields', (tester) async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct());
    final product = store.productById('p-test')!;
    final customer = await seedTestCustomer(
      store,
      customer: testCustomer(cuit: null, taxCondition: null),
    );
    final order = store.createOrder(customer);
    store.addToOrder(product, product.variants.first);
    expect(store.closeOrder(order.id), isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: order.id)),
      ),
    );

    expect(find.text('Total a facturar'), findsOneWidget);
    expect(find.text('CUIT'), findsNothing);
    expect(find.text('Condición'), findsNothing);
    expect(find.text('Subtotal'), findsNothing);
  });

  testWidgets('invoice hides WhatsApp when the customer has no phone', (
    tester,
  ) async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct());
    final product = store.productById('p-test')!;
    final customer = await seedTestCustomer(
      store,
      customer: testCustomer(phone: null),
    );
    final order = store.createOrder(customer);
    store.addToOrder(product, product.variants.first);
    expect(store.closeOrder(order.id), isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: order.id)),
      ),
    );

    expect(find.text('Total a facturar'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('+54 9 11 4555-0101'), findsNothing);
    expect(find.text('—'), findsNothing);
  });

  testWidgets('download invoice uses the current factura layout', (
    tester,
  ) async {
    final store = AppStore();
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    final closed = store.closedOrders.first;
    DraftOrder? downloaded;
    bool? includeCode;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: InvoicePage(
              orderId: closed.id,
              downloadInvoice:
                  (
                    value, {
                    includeProductCode,
                    includeCustomerName,
                    businessName,
                    view,
                    dollarRate,
                    liveOf,
                  }) async {
                    downloaded = value;
                    includeCode = includeProductCode;
                    return true;
                  },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('download-invoice')));
    await tester.pump();
    await tester.pump();

    expect(downloaded?.id, closed.id);
    expect(includeCode, isTrue);
    expect(find.text('Factura descargada.'), findsOneWidget);
  });

  testWidgets('closed orders can share the invoice pdf', (tester) async {
    final store = AppStore();
    addTearDown(store.dispose);
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    final closed = store.closedOrders.first;
    DraftOrder? shared;
    bool? includeCode;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: InvoicePage(
            orderId: closed.id,
            shareInvoice:
                (
                  value, {
                  includeProductCode,
                  includeCustomerName,
                  businessName,
                  sharePositionOrigin,
                  view,
                  dollarRate,
                  liveOf,
                }) async {
                  shared = value;
                  includeCode = includeProductCode;
                  return true;
                },
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('share-order')));
    await tester.pump();
    await tester.pump();

    expect(shared?.id, closed.id);
    expect(shared?.isClosed, isTrue);
    expect(includeCode, isTrue);
    expect(find.text('No se pudo compartir la factura.'), findsNothing);
  });

  testWidgets('invoice hides the product code when disabled', (tester) async {
    final store = AppStore();
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    store.setIncludeProductCodeInInvoice(false);
    final closed = store.closedOrders.first;
    expect(closed.includeProductCodeInInvoice, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(home: InvoicePage(orderId: closed.id)),
      ),
    );

    expect(find.text('REMERA TEST'), findsOneWidget);
    expect(find.textContaining('TST-0001'), findsNothing);
  });

  testWidgets('closing an order opens the billing view', (tester) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    final order = await seedTestOrder(store);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/pedido/${order.id}');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar pedido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();

    expect(find.textContaining('RESUMEN DE FACTURA'), findsOneWidget);
    expect(find.textContaining('by MODA STOCK'), findsOneWidget);
    expect(find.text('Total a facturar'), findsOneWidget);
    expect(order.isClosed, isTrue);
    expect(order.sena, 0);
    expect(find.text('Seña'), findsNothing);
  });

  testWidgets('closing an order prefills the configured deposit', (
    tester,
  ) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    final order = await seedTestOrder(store);
    store.setSenaAmount(5000);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/pedido/${order.id}');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar pedido'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('order-sena-field')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('order-sena-field')))
          .controller!
          .text,
      '5.000',
    );

    await tester.enterText(
      find.byKey(const ValueKey('order-sena-field')),
      '2000',
    );
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();

    expect(order.isClosed, isTrue);
    expect(order.sena, 2000);
    expect(find.text('Seña'), findsOneWidget);
    expect(find.text('Restante'), findsOneWidget);
  });

  testWidgets('reclosing keeps the last deposit of the order', (tester) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    final order = await seedTestOrder(store);
    store.setSenaAmount(5000);
    expect(store.closeOrder(order.id, sena: 2000), isTrue);
    expect(store.reopenOrder(order.id), ReopenOrderResult.reopened);
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/pedido/${order.id}');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar pedido'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('order-sena-field')))
          .controller!
          .text,
      '2.000',
    );

    await tester.enterText(
      find.byKey(const ValueKey('order-sena-field')),
      '3000',
    );
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();

    expect(order.isClosed, isTrue);
    expect(order.sena, 3000);
  });

  testWidgets('customers history opens billing for a closed order', (
    tester,
  ) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    final order = await seedTestOrder(store);
    expect(store.closeOrder(order.id), isTrue);
    final closed = store.closedOrders.first;
    final router = createRouter(session);

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/clientes/${closed.customer.id}');
    await tester.pumpAndSettle();
    await tester.tap(find.text(closed.orderNumber));
    await tester.pumpAndSettle();

    expect(find.textContaining('RESUMEN DE FACTURA'), findsOneWidget);
    expect(find.textContaining('by MODA STOCK'), findsOneWidget);
    expect(find.text('Total a facturar'), findsOneWidget);
  });

  test('invoice route points to the billing view of the order', () {
    expect(invoiceRoute('o1'), '/pedido/o1/facturar');
  });

  testWidgets('WhatsApp without a saved number does not ask for a phone', (
    tester,
  ) async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct());
    final product = store.productById('p-test')!;
    final customer = await seedTestCustomer(
      store,
      customer: testCustomer(phone: null),
    );
    final order = store.createOrder(customer);
    store.addToOrder(product, product.variants.first);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: WhatsAppButton(order: store.orderById(order.id)!),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Enviar por WhatsApp'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Cargá el teléfono'), findsNothing);
    expect(store.customerById(customer.id)!.phone, isNull);
  });
}
