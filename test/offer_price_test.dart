import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/catalog_guest_store.dart';
import 'package:store_app/models/company.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/theme/tokens.dart';
import 'package:store_app/widgets/offer_price.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/fake_catalog_request_access.dart';
import 'fakes/fake_company_access.dart';
import 'fakes/fake_customer_access.dart';
import 'fakes/fake_order_access.dart';
import 'fakes/fake_product_access.dart';

void main() {
  testWidgets('a dollar garment follows the live peso rate', (tester) async {
    final store = AppStore()
      ..applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: OfferPrice(product: product, labeled: true, quote: true),
          ),
        ),
      ),
    );

    expect(find.text(r'ARS$1.500'), findsOneWidget);

    store.applyDollarSettings(dollarRate: 1600, showPricesInDollars: false);
    await tester.pump();
    expect(find.text(r'ARS$1.600'), findsOneWidget);

    store.applyDollarSettings(dollarRate: 1600, showPricesInDollars: true);
    await tester.pump();
    expect(find.text(r'ARS$1.600'), findsOneWidget);
    expect(find.text(r'US$1'), findsOneWidget);
    final pesos = tester.widget<Text>(find.text(r'ARS$1.600'));
    final dollars = tester.widget<Text>(find.text(r'US$1'));
    expect(dollars.style?.color, AppColors.stockOk);
    expect(dollars.style!.fontSize!, lessThan(pesos.style!.fontSize!));
  });

  testWidgets('a peso garment keeps its pesos and moves only in dollars', (
    tester,
  ) async {
    final store = AppStore()
      ..applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    final product = testProduct(price: 1500);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: OfferPrice(product: product, labeled: true, quote: true),
          ),
        ),
      ),
    );

    expect(find.text(r'ARS$1.500'), findsOneWidget);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: false);
    await tester.pump();
    expect(find.text(r'ARS$1.500'), findsOneWidget);

    store.applyDollarSettings(dollarRate: 2000, showPricesInDollars: true);
    await tester.pump();
    expect(find.text(r'ARS$1.500'), findsOneWidget);
    expect(find.text(r'US$0,75'), findsOneWidget);
  });

  testWidgets('an unquoted price stays the stored peso amount', (tester) async {
    final store = AppStore()
      ..applyDollarSettings(dollarRate: 1500, showPricesInDollars: true);
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(body: OfferPrice(product: product)),
        ),
      ),
    );

    expect(find.text(r'$1'), findsOneWidget);
    expect(find.text(r'US$1'), findsNothing);
  });

  testWidgets('the catalog stays in pesos and keeps the usual price sign', (
    tester,
  ) async {
    final companies = FakeCompanyAccess();
    companies.companies['co1'] = Company(
      id: 'co1',
      name: 'Moda Stock',
      ownerId: 'u1',
      createdAt: DateTime.utc(2026, 9, 11),
      dollarRate: 1500,
      showPricesInDollars: true,
    );
    final guest = CatalogGuestStore(
      companyId: 'co1',
      companies: companies,
      products: FakeProductAccess(),
      customers: FakeCustomerAccess(),
      orders: FakeOrderAccess(),
      requests: FakeCatalogRequestAccess(),
    );
    addTearDown(guest.dispose);
    await guest.ready;
    final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);

    await tester.pumpWidget(
      ChangeNotifierProvider<CatalogGuestStore>.value(
        value: guest,
        child: MaterialApp(
          home: Scaffold(
            body: OfferPrice(product: product, labeled: true, quote: true),
          ),
        ),
      ),
    );

    expect(find.text(r'$1.500'), findsOneWidget);
    expect(find.textContaining('US\$'), findsNothing);
    expect(find.textContaining('ARS'), findsNothing);
  });
}
