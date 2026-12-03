import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/session_store.dart';
import 'package:store_app/models/company_role.dart';
import 'package:store_app/models/lot.dart';
import 'package:store_app/models/transport.dart';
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
  test(
    'equal split is stored on the lots and follows a later expense change',
    () async {
      final store = AppStore();
      addTearDown(store.dispose);
      await store.upsertLot(
        testLot(id: 'a', name: 'A', cost: 100, quantity: 1, unitCost: 100),
      );
      await store.upsertLot(
        testLot(id: 'b', name: 'B', cost: 200, quantity: 1, unitCost: 200),
      );
      await store.upsertLot(
        testLot(id: 'c', name: 'C', cost: 100, quantity: 1, unitCost: 100),
      );
      final stamp = DateTime.utc(2026, 3, 2);
      await store.upsertTransport(
        Transport(
          id: 't1',
          name: 'Envío',
          expenses: 300,
          date: stamp,
          createdAt: stamp,
          updatedAt: stamp,
        ),
      );
      await store.setTransportLots('t1', ['a', 'b', 'c']);
      expect(
        await store.distributeTransport('t1', TransportSplit.equal),
        isTrue,
      );
      expect(store.lotById('a')!.transportExpense, 100);
      expect(store.lotById('b')!.transportExpense, 100);
      expect(store.lotById('c')!.transportExpense, 100);

      final transport = store.transportById('t1')!;
      await store.upsertTransport(transport.copyWith(expenses: 600));
      expect(store.lotById('a')!.transportExpense, 200);
      expect(store.lotById('b')!.transportExpense, 200);
      expect(store.lotById('c')!.transportExpense, 200);

      expect(
        await store.distributeTransport('t1', TransportSplit.proportional),
        isTrue,
      );
      expect(store.lotById('a')!.transportExpense, 150);
      expect(store.lotById('b')!.transportExpense, 300);
      expect(store.lotById('c')!.transportExpense, 150);

      await store.deleteTransport('t1');
      expect(store.transportById('t1'), isNull);
      expect(store.lotById('a')!.transportId, isEmpty);
      expect(store.lotById('a')!.transportExpense, 0);
    },
  );

  test('proportional split is refused when the lots have no cost', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(
      testLot(id: 'a', cost: 0, quantity: null, unitCost: null),
    );
    final stamp = DateTime.utc(2026, 3, 2);
    await store.upsertTransport(
      Transport(id: 't1', expenses: 400, createdAt: stamp, updatedAt: stamp),
    );
    await store.setTransportLots('t1', ['a']);
    expect(
      await store.distributeTransport('t1', TransportSplit.proportional),
      isFalse,
    );
    expect(store.lotById('a')!.transportExpense, 0);
    expect(store.transportById('t1')!.split, isNull);
  });

  testWidgets('employee is redirected away from /transportes', (tester) async {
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

    router.go('/transportes');
    await tester.pumpAndSettle();

    expect(find.text('Nuevo transporte'), findsNothing);
    expect(router.state.uri.path, '/');
  });

  testWidgets('new transport starts today and an equal split updates the lot', (
    tester,
  ) async {
    _setPhoneView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(
      testLot(
        id: 'l1',
        name: 'Lote feria',
        cost: 40000,
        quantity: 8,
        unitCost: 5000,
      ),
    );
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);
    final router = createRouter(session);
    final today = DateTime.now();
    final label = formatLotDay(DateTime(today.year, today.month, today.day));

    await tester.pumpWidget(
      _app(store: store, session: session, router: router),
    );
    await tester.pumpAndSettle();

    router.go('/transportes');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-transport')));
    await tester.pumpAndSettle();

    expect(find.text(label), findsOneWidget);
    expect(find.text('Fecha'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('transport-date')));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del transporte'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('transport-name')),
      'Envío marzo',
    );
    await tester.enterText(
      find.byKey(const ValueKey('transport-expenses')),
      '8000',
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('save-transport')));
    await tester.tap(find.byKey(const ValueKey('save-transport')));
    await tester.pumpAndSettle();

    expect(store.transports, hasLength(1));
    expect(store.transports.single.name, 'Envío marzo');
    expect(store.transports.single.expenses, 8000);
    expect(store.transports.single.dateLabel, label);

    await tester.tap(find.text('Envío marzo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('assign-transport-lots')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('transport-lot-l1')));
    await tester.tap(find.byKey(const ValueKey('save-transport-lots')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('split-equal')));
    await tester.pumpAndSettle();

    expect(store.lotById('l1')!.transportExpense, 8000);
    expect(store.lotById('l1')!.cost, 40000);
    expect(store.lotById('l1')!.unitCost, 5000);
    expect(find.text('Total invertido'), findsOneWidget);
    expect(find.text('Invertido en lotes'), findsOneWidget);
    expect(find.text('recuperado del lote'), findsOneWidget);

    router.go('/lotes/l1');
    await tester.pumpAndSettle();

    expect(find.text('Gastos de transporte'), findsOneWidget);
    expect(find.text('Precio con gastos'), findsOneWidget);
    expect(find.text('Precio unitario'), findsOneWidget);
    expect(find.text('Precio unitario con gastos'), findsOneWidget);
    expect(find.text('\$6.000'), findsOneWidget);
    expect(find.text('\$48.000'), findsOneWidget);
    expect(find.text('\$8.000'), findsOneWidget);
    expect(find.text('Precio del lote'), findsOneWidget);
    expect(find.text('\$40.000'), findsOneWidget);
  });
}
