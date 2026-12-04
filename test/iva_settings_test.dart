import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/formatters.dart';
import 'package:store_app/data/product_filter_host.dart';
import 'package:store_app/features/settings/settings_page.dart';
import 'package:store_app/models/company.dart';
import 'package:store_app/models/company_role.dart';
import 'package:store_app/models/product.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/session_harness.dart';

void main() {
  testWidgets('settings can enable VAT and edit the percentage', (
    tester,
  ) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(store.ivaEnabled, isFalse);
    expect(find.text('Porcentaje de IVA'), findsNothing);

    final ivaSwitch = find.widgetWithText(SwitchListTile, 'IVA');
    await tester.ensureVisible(ivaSwitch);
    await tester.pumpAndSettle();
    await tester.tap(ivaSwitch);
    await tester.pumpAndSettle();

    expect(store.ivaEnabled, isTrue);
    expect(find.text('Porcentaje de IVA'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('iva-percent')), '10,5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(store.ivaPercent, 10.5);
    expect(find.text('10,5% sobre el subtotal del pedido'), findsOneWidget);
  });

  test('percent parser accepts comma and clamps in the store', () {
    expect(PercentFormat.tryParse('10,5'), 10.5);
    expect(PercentFormat.of(21), '21');
    expect(PercentFormat.of(10.5), '10,5');

    final store = AppStore();
    store.setIvaPercent(150);
    expect(store.ivaPercent, 100);

    store.setSenaAmount(2500);
    expect(store.senaAmount, 2500);
    store.setSenaAmount(-10);
    expect(store.senaAmount, 0);
  });

  testWidgets('settings can select clothing, footwear or both', (tester) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(store.rubro, CompanyRubro.ambos);
    expect(store.categoryChoices(), contains(ApparelCategory.remeras));
    expect(store.categoryChoices(), contains(ApparelCategory.zapatillas));

    await tester.tap(find.widgetWithText(FilterChip, 'Calzado'));
    await tester.pumpAndSettle();

    expect(store.rubro, CompanyRubro.ropa);
    expect(store.categoryChoices(), contains(ApparelCategory.remeras));
    expect(
      store.categoryChoices(),
      isNot(contains(ApparelCategory.zapatillas)),
    );

    await tester.tap(find.widgetWithText(FilterChip, 'Ropa'));
    await tester.pumpAndSettle();

    expect(store.rubro, CompanyRubro.ropa);

    await tester.tap(find.widgetWithText(FilterChip, 'Calzado'));
    await tester.pumpAndSettle();

    expect(store.rubro, CompanyRubro.ambos);

    await tester.tap(find.widgetWithText(FilterChip, 'Ropa'));
    await tester.pumpAndSettle();

    expect(store.rubro, CompanyRubro.calzado);
    expect(store.categoryChoices(), contains(ApparelCategory.pantuflas));
    expect(store.categoryChoices(), isNot(contains(ApparelCategory.remeras)));
  });

  testWidgets('settings can save a company phone number', (tester) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: session),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(find.text('Número de teléfono'), findsOneWidget);
    expect(find.byKey(const ValueKey('save-company-phone')), findsOneWidget);
    expect(session.company?.phone, isNull);

    await tester.ensureVisible(find.byKey(const ValueKey('company-phone')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('company-phone')),
      ' +54 9 11 5555-0101 ',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-company-phone')));
    await tester.pumpAndSettle();

    expect(session.company?.phone, '+54 9 11 5555-0101');

    await tester.enterText(find.byKey(const ValueKey('company-phone')), '  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(session.company?.phone, isNull);
  });

  test('store hides clothing products when the line is footwear', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct());
    expect(store.filteredProducts, isNotEmpty);

    store.setRubro(CompanyRubro.calzado);
    expect(store.filteredProducts, isEmpty);
    expect(store.visibleCategories, isEmpty);
    expect(store.categoryChoices().first.line, ApparelLine.calzado);
  });

  test('stock filters only list categories with garments', () async {
    final store = AppStore();
    expect(store.visibleCategories, isEmpty);

    await store.upsertProduct(testProduct());
    await store.upsertProduct(
      testProduct(id: 'p-jeans', category: ApparelCategory.jeans),
    );

    expect(store.visibleCategories, [
      ApparelCategory.remeras,
      ApparelCategory.jeans,
    ]);
    expect(
      store.visibleCategories,
      isNot(contains(ApparelCategory.musculosas)),
    );
    expect(store.categoryChoices(), contains(ApparelCategory.musculosas));
  });

  test(
    'stock filters list categories and audiences with more garments first',
    () async {
      final store = AppStore();
      await store.upsertProduct(testProduct(id: 'p-r1'));
      await store.upsertProduct(
        testProduct(
          id: 'p-j1',
          sku: 'TST-0002',
          category: ApparelCategory.jeans,
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p-j2',
          sku: 'TST-0003',
          category: ApparelCategory.jeans,
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p-m1',
          sku: 'TST-0004',
          category: ApparelCategory.jeans,
          audience: ApparelAudience.mujer,
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p-m2',
          sku: 'TST-0005',
          category: ApparelCategory.jeans,
          audience: ApparelAudience.mujer,
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p-h1',
          sku: 'TST-0006',
          category: ApparelCategory.jeans,
          audience: ApparelAudience.hombre,
        ),
      );

      expect(store.visibleCategories, [
        ApparelCategory.jeans,
        ApparelCategory.remeras,
      ]);
      expect(store.visibleAudiences, [
        ApparelAudience.mujer,
        ApparelAudience.hombre,
      ]);
    },
  );

  test('stock filters hide audience when only one public is used', () async {
    final store = AppStore();
    expect(store.visibleAudiences, isEmpty);
    expect(store.showAudienceFilter, isFalse);

    await store.upsertProduct(testProduct(audience: ApparelAudience.mujer));
    expect(store.visibleAudiences, [ApparelAudience.mujer]);
    expect(store.showAudienceFilter, isFalse);

    store.selectChipAudience(ApparelAudience.mujer);
    expect(store.filteredProducts, hasLength(1));

    await store.upsertProduct(
      testProduct(id: 'p-h', sku: 'TST-0002', audience: ApparelAudience.hombre),
    );
    expect(store.visibleAudiences, [
      ApparelAudience.hombre,
      ApparelAudience.mujer,
    ]);
    expect(store.showAudienceFilter, isTrue);
    expect(store.visibleAudiences, isNot(contains(ApparelAudience.bebe)));
  });

  testWidgets('settings shows the catalog share link', (tester) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: session),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(find.text('Compartir catálogo'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-share')), findsOneWidget);
    expect(session.catalogShareUrl(), '/catalogo/${session.companyId}');
    expect(find.text('/catalogo/${session.companyId}'), findsNothing);
    expect(find.byTooltip('Copiar enlace'), findsNothing);
    expect(
      find.text(
        'Configurá tu WhatsApp primero. Es necesario para que tus clientes puedan contactarte.',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('company-phone')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('company-phone')),
      '+54 9 11 5555-0101',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-company-phone')));
    await tester.pumpAndSettle();

    expect(find.text('/catalogo/${session.companyId}'), findsOneWidget);
    expect(find.byTooltip('Copiar enlace'), findsOneWidget);
    expect(
      find.text('Tus clientes arman un pedido y te lo envían por WhatsApp.'),
      findsOneWidget,
    );
  });

  testWidgets('settings can set a default deposit for business orders', (
    tester,
  ) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(store.senaAmount, 0);
    expect(find.text('Seña'), findsOneWidget);
    expect(find.byKey(const ValueKey('sena-amount')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('sena-amount')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('sena-amount')), '5000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(store.senaAmount, 5000);
    expect(
      find.text(
        'Monto por defecto al cerrar un pedido. Solo aplica al modo negocio.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('settings can include the product code on invoices', (
    tester,
  ) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(store.includeProductCodeInInvoice, isTrue);
    expect(
      find.text('El código aparece junto al nombre en la factura'),
      findsOneWidget,
    );

    final skuSwitch = find.widgetWithText(
      SwitchListTile,
      'Código de producto en la factura',
    );
    await tester.ensureVisible(skuSwitch);
    await tester.pumpAndSettle();
    await tester.tap(skuSwitch);
    await tester.pumpAndSettle();

    expect(store.includeProductCodeInInvoice, isFalse);
    expect(
      find.text('Desactivado. La factura muestra solo el nombre.'),
      findsOneWidget,
    );
  });

  testWidgets('customer name on invoices starts off and can be enabled', (
    tester,
  ) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    expect(store.includeCustomerNameInInvoice, isFalse);
    expect(
      find.text('Desactivado. La factura no muestra el nombre.'),
      findsOneWidget,
    );

    final nameSwitch = find.widgetWithText(
      SwitchListTile,
      'Nombre del cliente en la factura',
    );
    await tester.ensureVisible(nameSwitch);
    await tester.pumpAndSettle();
    await tester.tap(nameSwitch);
    await tester.pumpAndSettle();

    expect(store.includeCustomerNameInInvoice, isTrue);
    expect(
      find.text('El nombre del cliente aparece en la factura'),
      findsOneWidget,
    );
  });

  testWidgets('customer name on invoices stays on the company', (tester) async {
    final store = AppStore();
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: session),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    final nameSwitch = find.widgetWithText(
      SwitchListTile,
      'Nombre del cliente en la factura',
    );
    await tester.ensureVisible(nameSwitch);
    await tester.pumpAndSettle();
    await tester.tap(nameSwitch);
    await tester.pumpAndSettle();

    expect(session.company?.includeCustomerNameInInvoice, isTrue);
    expect(store.includeCustomerNameInInvoice, isTrue);
    expect(
      find.text('El nombre del cliente aparece en la factura'),
      findsOneWidget,
    );

    final reloaded = AppStore()
      ..setIncludeCustomerNameInInvoice(
        session.company!.includeCustomerNameInInvoice,
      );
    expect(reloaded.includeCustomerNameInInvoice, isTrue);
  });

  testWidgets(
    'an employee sees the customer name setting and cannot change it',
    (tester) async {
      final session = await signedInMemberSession(role: CompanyRole.employee);
      addTearDown(session.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: AppStore()),
            ChangeNotifierProvider.value(value: session),
          ],
          child: const MaterialApp(home: Scaffold(body: SettingsPage())),
        ),
      );

      final nameSwitch = find.widgetWithText(
        SwitchListTile,
        'Nombre del cliente en la factura',
      );
      await tester.ensureVisible(nameSwitch);
      await tester.pumpAndSettle();

      final tile = tester.widget<SwitchListTile>(nameSwitch);
      expect(tile.onChanged, isNull);
      expect(tile.value, isFalse);

      await tester.tap(nameSwitch);
      await tester.pumpAndSettle();
      expect(session.company?.includeCustomerNameInInvoice, isFalse);
    },
  );
}
