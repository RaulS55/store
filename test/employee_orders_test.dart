import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/order_share.dart';
import 'package:store_app/models/order.dart';

import 'fakes/catalog_harness.dart';

void main() {
  test('catalog starts empty', () {
    final store = AppStore();
    expect(store.products, isEmpty);
    expect(store.orders, isEmpty);
    expect(store.closedOrders, isEmpty);
    expect(store.customers, isEmpty);
  });

  test(
    'an order with a product has customer, total and WhatsApp text',
    () async {
      final store = AppStore();
      final order = await seedTestOrder(store);
      expect(order.customer.name, 'Mónica Fernández');
      expect(order.lines, isNotEmpty);
      expect(order.total, greaterThan(0));
      expect(order.categorySummary, isNotEmpty);
      expect(order.customer.whatsappDigits, startsWith('54'));
      expect(OrderShare.message(order), contains(order.orderNumber));
      final whatsapp = OrderShare.whatsappUri(order);
      expect(whatsapp, isNotNull);
      expect(whatsapp!.path, contains(order.customer.whatsappDigits));

      final created = await store.addCustomer(name: '  Juan Pérez  ');
      expect(created.name, 'Juan Pérez');
      expect(created.phone, isNull);
      expect(created.cuit, isNull);
      expect(created.taxCondition, isNull);
      expect(store.customers.first, created);
    },
  );

  test(
    'closed orders leave the active list and stay in customer history',
    () async {
      final store = AppStore();
      final order = await seedTestOrder(store);
      final customerId = order.customer.id;
      expect(store.closeOrder(order.id), isTrue);
      expect(store.orders.any((item) => item.id == order.id), isFalse);
      expect(store.closedOrders.any((item) => item.id == order.id), isTrue);

      final history = store.ordersForCustomer(customerId);
      expect(
        history.any((item) => item.id == order.id && item.isClosed),
        isTrue,
      );
      expect(history.any((item) => item.isActive), isFalse);
    },
  );

  test(
    'VAT is disabled by default and applies only to active orders',
    () async {
      final store = AppStore();
      final order = await seedTestOrder(store);
      expect(store.ivaEnabled, isFalse);
      expect(order.iva, 0);
      expect(order.total, order.subtotal);
      expect(OrderShare.message(order), isNot(contains('IVA')));

      store.setIvaEnabled(true);
      store.setIvaPercent(10.5);
      expect(order.ivaEnabled, isTrue);
      expect(order.ivaPercent, 10.5);
      expect(order.iva, closeTo(order.subtotal * 0.105, 0.001));
      expect(order.total, closeTo(order.subtotal + order.iva, 0.001));
      expect(OrderShare.message(order), contains('IVA (10.5%)'));

      final closedId = order.id;
      expect(store.closeOrder(closedId), isTrue);
      store.setIvaPercent(21);
      store.setIvaEnabled(false);
      final closed = store.orderById(closedId)!;
      expect(closed.ivaEnabled, isTrue);
      expect(closed.ivaPercent, 10.5);

      final created = store.createOrder(store.customers.first);
      expect(created.ivaEnabled, isFalse);
      expect(created.ivaPercent, 21);
    },
  );

  test(
    'product code is included by default and omitted when disabled',
    () async {
      final store = AppStore();
      final order = await seedTestOrder(store);
      expect(store.includeProductCodeInInvoice, isTrue);
      expect(order.includeProductCodeInInvoice, isTrue);
      expect(OrderShare.message(order), contains('TST-0001 - Remera test'));

      store.setIncludeProductCodeInInvoice(false);
      expect(order.includeProductCodeInInvoice, isFalse);
      expect(OrderShare.message(order), isNot(contains('TST-0001 - ')));

      final closedId = order.id;
      expect(store.closeOrder(closedId), isTrue);
      store.setIncludeProductCodeInInvoice(true);
      final closed = store.orderById(closedId)!;
      expect(closed.includeProductCodeInInvoice, isFalse);
      expect(OrderShare.message(closed), isNot(contains('TST-0001 - ')));

      final created = store.createOrder(store.customers.first);
      expect(created.includeProductCodeInInvoice, isTrue);
    },
  );

  test('customer name is omitted from invoices unless enabled', () async {
    final store = AppStore();
    final order = await seedTestOrder(store);
    expect(store.includeCustomerNameInInvoice, isFalse);
    expect(order.includeCustomerNameInInvoice, isFalse);

    store.setIncludeCustomerNameInInvoice(true);
    expect(order.includeCustomerNameInInvoice, isTrue);

    final closedId = order.id;
    expect(store.closeOrder(closedId), isTrue);
    store.setIncludeCustomerNameInInvoice(false);
    final closed = store.orderById(closedId)!;
    expect(closed.includeCustomerNameInInvoice, isTrue);

    final created = store.createOrder(store.customers.first);
    expect(created.includeCustomerNameInInvoice, isFalse);
  });

  test(
    'WhatsApp without a saved number shares text for the contact picker',
    () async {
      final store = AppStore();
      await store.upsertProduct(testProduct());
      final product = store.productById('p-test')!;
      final customer = await seedTestCustomer(
        store,
        customer: testCustomer(phone: null),
      );
      final order = store.createOrder(customer);
      store.addToOrder(product, product.variants.first);

      final uri = OrderShare.whatsappUri(order);
      expect(uri, isNotNull);
      expect(uri!.host, 'wa.me');
      expect(uri.path.replaceAll('/', ''), isEmpty);
      expect(uri.queryParameters['text'], contains(order.orderNumber));
      expect(uri.queryParameters['text'], contains(customer.name));
    },
  );

  test(
    'WhatsApp text counts the deposit and partial payments together',
    () async {
      final store = AppStore();
      final order = await seedTestOrder(store);
      expect(store.setOrderSena(order.id, 2500), isTrue);
      expect(
        store.setOrderPayments(order.id, [
          OrderPayment(amount: 1000, createdAt: DateTime.utc(2026, 10, 1)),
          OrderPayment(amount: 500, createdAt: DateTime.utc(2026, 10, 2)),
        ]),
        isTrue,
      );
      final text = OrderShare.message(order);
      expect(text, contains('Seña: \$2.500,00'));
      expect(text, contains('Pago 1: \$1.000,00'));
      expect(text, contains('Pago 2: \$500,00'));
      expect(text, contains('Restante: \$6.000,00'));
    },
  );
}
