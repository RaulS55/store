import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/features/settings/settings_page.dart';
import 'package:store_app/models/company_role.dart';

import 'fakes/session_harness.dart';

void main() {
  testWidgets('dollar view asks for a rate and keeps pesos if cancelled', (
    tester,
  ) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    final dollarSwitch = find.widgetWithText(
      SwitchListTile,
      'Ver precios en dólares',
    );
    await tester.ensureVisible(dollarSwitch);
    await tester.pumpAndSettle();
    expect(
      find.text('Sin cotización, los precios siguen en pesos.'),
      findsOneWidget,
    );

    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();

    expect(find.text('Asigná el valor del dólar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dollar-rate-cancel')));
    await tester.pumpAndSettle();

    expect(store.dollarRate, isNull);
    expect(store.showPricesInDollars, isFalse);
    expect(find.text('Asigná el valor del dólar'), findsNothing);
  });

  testWidgets('dollar view stores the rate from the sheet', (tester) async {
    final store = AppStore();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    final dollarSwitch = find.widgetWithText(
      SwitchListTile,
      'Ver precios en dólares',
    );
    await tester.ensureVisible(dollarSwitch);
    await tester.pumpAndSettle();
    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('dollar-rate-sheet-input')),
      '1.500',
    );
    await tester.tap(find.byKey(const ValueKey('save-dollar-rate')));
    await tester.pumpAndSettle();

    expect(store.dollarRate, 1500);
    expect(store.showPricesInDollars, isTrue);
    expect(
      find.text('Cotización 1.500. La vista de precios queda en dólares.'),
      findsOneWidget,
    );

    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();

    expect(store.dollarRate, 1500);
    expect(store.showPricesInDollars, isFalse);
    expect(find.text('Asigná el valor del dólar'), findsNothing);
    expect(
      find.text('Cotización 1.500. La vista de precios queda en pesos.'),
      findsOneWidget,
    );

    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();
    expect(store.showPricesInDollars, isTrue);
    expect(find.text('Asigná el valor del dólar'), findsNothing);
  });

  testWidgets('clearing the dollar rate turns the dollar view off', (
    tester,
  ) async {
    final store = AppStore()
      ..applyDollarSettings(dollarRate: 1500, showPricesInDollars: true);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    final field = find.byKey(const ValueKey('dollar-rate'));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(store.dollarRate, isNull);
    expect(store.showPricesInDollars, isFalse);
  });

  testWidgets('dollar settings persist on the company', (tester) async {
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

    final dollarSwitch = find.widgetWithText(
      SwitchListTile,
      'Ver precios en dólares',
    );
    await tester.ensureVisible(dollarSwitch);
    await tester.pumpAndSettle();
    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('dollar-rate-sheet-input')),
      '1495,50',
    );
    await tester.tap(find.byKey(const ValueKey('save-dollar-rate')));
    await tester.pumpAndSettle();

    expect(session.company?.dollarRate, 1495.5);
    expect(session.company?.showPricesInDollars, isTrue);
    expect(store.dollarRate, 1495.5);
    expect(store.showPricesInDollars, isTrue);
  });

  testWidgets('an employee can see the dollar rate and cannot change it', (
    tester,
  ) async {
    final session = createSessionStore()..start();
    addTearDown(session.dispose);
    await session.signUp(
      email: 'owner@moda.stock',
      password: 'secret12',
      displayName: 'Valeria Soto',
      companyName: 'Moda Stock',
    );
    await session.setCompanyDollar(dollarRate: 1600, showPricesInDollars: true);
    final invitation = await session.inviteEmployee(
      'emp@moda.stock',
      role: CompanyRole.employee,
    );
    await session.signOut();
    await session.signUp(
      email: 'emp@moda.stock',
      password: 'secret12',
      displayName: 'Ana Pérez',
      inviteCompanyId: invitation.companyId,
      inviteId: invitation.id,
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: AppStore()),
          ChangeNotifierProvider.value(value: session),
        ],
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );

    final dollarSwitch = find.widgetWithText(
      SwitchListTile,
      'Ver precios en dólares',
    );
    await tester.ensureVisible(dollarSwitch);
    await tester.pumpAndSettle();

    final tile = tester.widget<SwitchListTile>(dollarSwitch);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('dollar-rate')),
    );
    expect(tile.onChanged, isNull);
    expect(tile.value, isTrue);
    expect(field.enabled, isFalse);
    expect(
      find.text('Cotización 1.600. La vista de precios queda en dólares.'),
      findsOneWidget,
    );

    await tester.tap(dollarSwitch);
    await tester.pumpAndSettle();
    expect(session.company?.showPricesInDollars, isTrue);
    expect(session.company?.dollarRate, 1600);
  });
}
