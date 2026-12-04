import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/picked_image_file.dart';
import 'package:store_app/data/session_store.dart';
import 'package:store_app/features/product/product_form_page.dart';
import 'package:store_app/models/company.dart';
import 'package:store_app/models/company_role.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/models/stock_layer.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/fake_image_access.dart';
import 'fakes/fake_product_access.dart';
import 'fakes/session_harness.dart';

Finder _fieldWithHint(String hint) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.hintText == hint,
  );
}

Widget _formApp(
  AppStore store, {
  String? productId,
  SessionStore? session,
  Future<List<PickedImageFile>> Function({required int limit})? pickImages,
}) {
  final form = pickImages == null
      ? ProductFormPage(id: productId)
      : ProductFormPage(id: productId, pickImages: pickImages);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: store),
      if (session != null) ChangeNotifierProvider.value(value: session),
    ],
    child: MaterialApp(home: Scaffold(body: form)),
  );
}

void _setTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('isSkuInUse detects another product with the same SKU', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p1', sku: 'CJL-0255'));

    expect(store.isSkuInUse('CJL-0255'), isTrue);
    expect(store.isSkuInUse('cjl-0255'), isTrue);
    expect(store.isSkuInUse('CJL-0255', excludingProductId: 'p1'), isFalse);
    expect(store.isSkuInUse('OTRO-1'), isFalse);
  });

  test('nextSku skips codes already assigned', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p1', sku: 'MS-0001'));
    await store.upsertProduct(testProduct(id: 'p2', sku: 'MS-0002'));

    expect(store.nextSku(), 'MS-0003');
  });

  test('suggestedSku continues the last custom code', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(
        id: 'p1',
        sku: 'CJL-0255',
        createdAt: DateTime.utc(2026, 9, 11),
      ),
    );

    expect(store.suggestedSku(), 'CJL-0256');
    expect(store.isSkuInUse(store.suggestedSku()), isFalse);
  });

  test('suggestedSku skips a custom code that is already taken', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(
        id: 'p1',
        sku: 'CJL-0255',
        createdAt: DateTime.utc(2026, 9, 10),
      ),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p2',
        sku: 'CJL-0256',
        createdAt: DateTime.utc(2026, 9, 11),
      ),
    );

    expect(store.suggestedSku(), 'CJL-0257');
  });

  test(
    'suggestedSku uses the default sequence after a generated code',
    () async {
      final store = AppStore();
      await store.upsertProduct(
        testProduct(
          id: 'p1',
          sku: 'CJL-0255',
          createdAt: DateTime.utc(2026, 9, 10),
        ),
      );
      await store.upsertProduct(
        testProduct(
          id: 'p2',
          sku: 'MS-0001',
          createdAt: DateTime.utc(2026, 9, 11),
        ),
      );

      expect(store.suggestedSku(), 'MS-0002');
    },
  );

  testWidgets('new product form prefills the next custom SKU', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(
      testProduct(
        id: 'p1',
        sku: 'CJL-0255',
        createdAt: DateTime.utc(2026, 9, 11),
      ),
    );
    await tester.pumpWidget(_formApp(store));

    final sku = tester.widget<TextFormField>(
      find.byKey(const ValueKey('product-sku')),
    );
    expect(sku.controller?.text, 'CJL-0256');
  });

  testWidgets('SKU field can be cleared', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    final sku = find.byKey(const ValueKey('product-sku'));
    expect(tester.widget<TextFormField>(sku).controller?.text, isNotEmpty);
    expect(find.byKey(const ValueKey('clear-sku')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clear-sku')));
    await tester.pump();

    expect(tester.widget<TextFormField>(sku).controller?.text, isEmpty);
    expect(find.byKey(const ValueKey('clear-sku')), findsNothing);
  });

  testWidgets('price field groups thousands with a dot', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    final price = _fieldWithHint('Ej. 12.500');
    final field = tester.widget<TextField>(price);

    await tester.enterText(price, '12a3b');
    await tester.pump();
    expect(field.controller!.text, '123');

    await tester.enterText(price, '1000');
    await tester.pump();
    expect(field.controller!.text, '1.000');

    await tester.enterText(price, '12500');
    await tester.pump();
    expect(field.controller!.text, '12.500');
  });

  testWidgets('price currency converts the typed amount with the dollar rate', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore()
      ..applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    await tester.pumpWidget(_formApp(store));

    final price = _fieldWithHint('Ej. 12.500');
    await tester.enterText(price, '1500');
    await tester.pump();
    final controller = tester.widget<TextField>(price).controller!;
    expect(controller.text, '1.500');

    await tester.tap(find.byKey(const ValueKey('product-price-currency')));
    await tester.pumpAndSettle();

    expect(find.text('Asigná el valor del dólar'), findsNothing);
    expect(controller.text, '1');
    expect(find.text('USD'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('product-price-currency')));
    await tester.pumpAndSettle();

    expect(controller.text, '1.500');
    expect(find.text('ARS'), findsOneWidget);
  });

  testWidgets('switching to dollars asks for a rate when none is stored', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await tester.pumpWidget(_formApp(store));

    final price = _fieldWithHint('Ej. 12.500');
    await tester.enterText(price, '1500');
    await tester.pump();
    final controller = tester.widget<TextField>(price).controller!;

    await tester.tap(find.byKey(const ValueKey('product-price-currency')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dollar-rate-cancel')));
    await tester.pumpAndSettle();

    expect(store.dollarRate, isNull);
    expect(controller.text, '1.500');
    expect(find.text('ARS'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('product-price-currency')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('dollar-rate-sheet-input')),
      '1.500',
    );
    await tester.tap(find.byKey(const ValueKey('save-dollar-rate')));
    await tester.pumpAndSettle();

    expect(store.dollarRate, 1500);
    expect(store.showPricesInDollars, isFalse);
    expect(controller.text, '1');
    expect(find.text('USD'), findsOneWidget);
  });

  testWidgets('SKU field indicates when the value is already in use', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(sku: 'CJL-0255'));
    await tester.pumpWidget(_formApp(store));

    await tester.enterText(_fieldWithHint('Ej. CJL-0255'), 'CJL-0255');
    await tester.pump();

    expect(find.text('Este SKU ya está en uso'), findsOneWidget);
  });

  testWidgets('editing a product does not flag its own SKU as in use', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-own', sku: 'CJL-0255'));
    await tester.pumpWidget(_formApp(store, productId: 'p-own'));

    await tester.enterText(_fieldWithHint('Ej. CJL-0255'), 'CJL-0255');
    await tester.pump();

    expect(find.text('Este SKU ya está en uso'), findsNothing);
  });

  testWidgets('custom size chip label has no plus in the text', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    expect(find.text('+ Talle'), findsNothing);
    expect(find.text('Talle'), findsOneWidget);
    expect(find.text('Talle en prenda'), findsOneWidget);
    expect(find.text('Talle equivalente'), findsOneWidget);
    expect(find.text('+ Color'), findsNothing);
    expect(find.text('Color'), findsOneWidget);
  });

  testWidgets('editing a product loads the equivalent size', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-eq').copyWith(equivalentSizes: const {'M': '38'}),
    );
    await tester.pumpWidget(_formApp(store, productId: 'p-eq'));

    final field = find.byKey(const ValueKey('equivalent-size-M'));
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, '38');
  });

  test('used categories come from saved products', () async {
    final store = AppStore();
    expect(store.usedCategories, isEmpty);

    await store.upsertProduct(testProduct());
    expect(store.usedCategories, [ApparelCategory.remeras]);
    expect(
      store.categorySuggestions(query: 're'),
      contains(ApparelCategory.remeras),
    );
    expect(store.categorySuggestions(query: ''), [ApparelCategory.remeras]);
  });

  test('uncategorized products stay in the catalog', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-none', category: null));
    store.setRubro(CompanyRubro.calzado);
    expect(store.filteredProducts, isNotEmpty);
  });

  test('custom category products stay in the catalog', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(
        id: 'p-custom',
        category: ApparelCategory.custom('Pantalones cargo'),
      ),
    );
    store.setRubro(CompanyRubro.calzado);
    expect(store.filteredProducts, isNotEmpty);
    expect(store.filteredProducts.first.categoryLabel, 'Pantalones cargo');
  });

  testWidgets('category field is optional and suggests used values', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct());
    await tester.pumpWidget(_formApp(store));

    expect(find.text('Elegí una categoría'), findsNothing);
    expect(find.text('Seleccioná una categoría'), findsNothing);

    final category = _fieldWithHint('Ej. Remeras');
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(find.text('Remeras'), findsOneWidget);

    await tester.enterText(category, 'Rem');
    await tester.pumpAndSettle();
    expect(find.text('Remeras'), findsWidgets);
  });

  test('used categories include custom labels from saved products', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(category: ApparelCategory.custom('Pantalones cargo')),
    );

    expect(store.usedCategories, [ApparelCategory.custom('Pantalones cargo')]);
    expect(
      store.categorySuggestions(query: 'cargo'),
      contains(ApparelCategory.custom('Pantalones cargo')),
    );
    expect(
      store.visibleCategories,
      contains(ApparelCategory.custom('Pantalones cargo')),
    );
    expect(
      store.resolveCategory('pantalones cargo')?.label,
      'Pantalones cargo',
    );
  });

  testWidgets('product form saves a typed custom category', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-own'));
    await tester.pumpWidget(_formApp(store, productId: 'p-own'));

    await tester.enterText(
      find.byKey(const ValueKey('product-category')),
      'Pantalones cargo',
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-own')!.categoryLabel, 'Pantalones cargo');
    expect(store.productById('p-own')!.category?.isCustom, isTrue);
  });

  test('used brands come from saved products', () async {
    final store = AppStore();
    expect(store.brandSuggestions(''), isEmpty);

    await store.upsertProduct(testProduct(brand: 'Urban Threads'));
    await store.upsertProduct(
      testProduct(id: 'p2', sku: 'TST-0002', brand: ''),
    );
    expect(store.allBrands, ['Urban Threads']);
    expect(store.brandSuggestions('urb'), ['Urban Threads']);
    expect(store.brandSuggestions(''), ['Urban Threads']);
    expect(store.resolveBrand('urban threads'), 'Urban Threads');
  });

  testWidgets('brand field is optional and suggests used values', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(brand: 'Urban Threads'));
    await tester.pumpWidget(_formApp(store));

    final brand = _fieldWithHint('Ej. Urban Threads');
    await tester.tap(brand);
    await tester.pumpAndSettle();
    expect(find.text('Urban Threads'), findsOneWidget);

    await tester.enterText(brand, 'Urb');
    await tester.pumpAndSettle();
    expect(find.text('Urban Threads'), findsWidgets);
  });

  test('audience chip filters the catalog', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-m', audience: ApparelAudience.mujer),
    );
    await store.upsertProduct(
      testProduct(id: 'p-h', sku: 'TST-0002', audience: ApparelAudience.hombre),
    );

    store.selectChipAudience(ApparelAudience.mujer);
    expect(store.filteredProducts, hasLength(1));
    expect(store.filteredProducts.first.id, 'p-m');
  });

  testWidgets('audience chips are optional and can be cleared', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    expect(find.text('Público'), findsOneWidget);
    final mujer = find.widgetWithText(ChoiceChip, 'Mujer');
    expect(mujer, findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Hombre'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Infantil'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Bebé'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Juvenil'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Unisex'), findsOneWidget);

    await tester.tap(mujer);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(mujer).selected, isTrue);

    await tester.tap(mujer);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(mujer).selected, isFalse);
  });

  testWidgets('edit form shows a save button in the header', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-own', name: 'Campera'));
    await tester.pumpWidget(_formApp(store, productId: 'p-own'));

    expect(find.byKey(const ValueKey('save-product-appbar')), findsOneWidget);
    expect(find.text('Guardar prenda'), findsNWidgets(2));

    await tester.enterText(
      _fieldWithHint('Ej. Campera de cuero'),
      'Campera XL',
    );
    await tester.tap(find.byKey(const ValueKey('save-product-appbar')));
    await tester.pump();

    expect(store.productById('p-own')!.name, 'Campera XL');
  });

  testWidgets('hiding a garment from the catalog keeps business stock', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-own', stock: 6));
    await tester.pumpWidget(_formApp(store, productId: 'p-own'));

    final tile = find.byKey(const ValueKey('hide-from-catalog'));
    expect(tile, findsOneWidget);
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(find.text('Ocultar en catálogo'), findsOneWidget);

    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    final saved = store.productById('p-own')!;
    expect(saved.hiddenFromCatalog, isTrue);
    expect(saved.stock, 6);
    expect(saved.isOutOfStock, isFalse);
    expect(store.filteredProducts.single.stock, 6);
  });

  testWidgets('new product form keeps save only at the bottom', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    expect(find.byKey(const ValueKey('save-product-appbar')), findsNothing);
    expect(find.text('Guardar prenda'), findsOneWidget);
  });

  testWidgets('form header paints an opaque background', (tester) async {
    _setTallView(tester);
    await tester.pumpWidget(_formApp(AppStore()));

    final material = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Nueva prenda'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.color, isNotNull);
    expect(material.color!.alpha, 255);
  });

  testWidgets(
    'add photo tile scrolls with the form and clips under the header',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_formApp(AppStore()));

      final header = find.text('Nueva prenda');
      final addPhoto = find.text('Agregar foto (máx. 3)');
      final startTop = tester.getTopLeft(addPhoto).dy;
      expect(startTop, greaterThanOrEqualTo(tester.getRect(header).bottom));

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(addPhoto).dy, lessThan(startTop));
      expect(addPhoto.hitTestable(), findsNothing);
    },
  );

  testWidgets('dragging photos reorders them and saves the new cover', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(
      testProduct(
        id: 'p-img',
      ).copyWith(images: const ['img-a', 'img-b', 'img-c']),
    );

    await tester.pumpWidget(_formApp(store, productId: 'p-img'));
    await tester.pump();

    final from = find.byKey(const ValueKey('product-image-tile-img-c'));
    final to = find.byKey(const ValueKey('product-image-tile-img-a'));
    final start = tester.getCenter(from);
    final end = tester.getCenter(to);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(end);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('Portada'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-img')!.images, ['img-c', 'img-a', 'img-b']);
  });

  testWidgets('picking a photo compresses it at once and does not upload yet', (
    tester,
  ) async {
    _setTallView(tester);
    final original = _png();
    final images = FakeImageAccess();
    final logs = <String>[];
    final store = AppStore(
      products: FakeProductAccess(),
      images: images,
      log: logs.add,
    );
    addTearDown(store.dispose);
    store.bindCompany('co1');

    await tester.pumpWidget(
      _formApp(
        store,
        pickImages: ({required int limit}) async {
          return [PickedImageFile(name: 'foto.png', bytes: original)];
        },
      ),
    );

    await tester.tap(find.text('Agregar'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();

    expect(images.uploads, isEmpty);
    expect(logs.where((line) => line.startsWith('Image compress start')), [
      'Image compress start originalBytes=${original.lengthInBytes}',
    ]);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  test('lot suggestions filter by name and date', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertLot(testLot(id: 'l2', name: 'Lote depósito'));

    expect(store.lotSuggestions(''), hasLength(2));
    expect(store.lotSuggestions('fer').map((lot) => lot.id), ['l1']);
    expect(store.resolveLot('Lote feria')?.id, 'l1');
    expect(store.resolveLot('lote depósito')?.id, 'l2');
    expect(store.resolveLot('no existe'), isNull);
  });

  test('lot suggestions do not mix weight and unit lots', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertLot(
      testLot(id: 'l2', name: 'Lote kilo', weightKg: 12.5, unitCost: null),
    );

    expect(store.lotSuggestions('', byWeight: false).map((lot) => lot.id), [
      'l1',
    ]);
    expect(store.lotSuggestions('', byWeight: true).map((lot) => lot.id), [
      'l2',
    ]);
    expect(store.resolveLot('Lote kilo', byWeight: false), isNull);
    expect(store.resolveLot('Lote feria', byWeight: true), isNull);
    expect(store.resolveLot('Lote kilo', byWeight: true)?.byWeight, isTrue);
    expect(
      store.lotSuggestions('').map((lot) => lot.id),
      containsAll(['l1', 'l2']),
    );
  });

  test('restocking a weight garment adds kilos on a weight lot', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'lu', name: 'Unidades'));
    await store.upsertLot(
      testLot(id: 'lk', name: 'Kilos', weightKg: 20, unitCost: null),
    );
    await store.upsertProduct(
      Product(
        id: 'p-kg',
        name: 'Bulto',
        sku: 'B-1',
        brand: 'Test',
        price: 1000,
        images: const [],
        variants: const [],
        createdAt: DateTime.utc(2026, 9, 11),
        updatedAt: DateTime.utc(2026, 9, 11),
        byWeight: true,
        weightKg: 4,
        sizeRange: 'S - XXL',
        lotId: 'lk',
      ),
    );

    expect(
      await store.restockWeight(productId: 'p-kg', addKg: 1.5, lotId: 'lu'),
      isFalse,
    );
    expect(store.productById('p-kg')!.weightKg, 4);
    expect(
      await store.restockWeight(productId: 'p-kg', addKg: 1.5, lotId: 'lk'),
      isTrue,
    );
    expect(store.productById('p-kg')!.weightKg, 5.5);
    expect(store.productById('p-kg')!.lotId, 'lk');
    expect(store.productById('p-kg')!.sizeRange, 'S - XXL');
  });

  testWidgets('owner can assign a lot on the product form', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertLot(testLot(id: 'l2', name: 'Lote depósito'));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(_formApp(store, session: session));
    await tester.pump();

    final lot = find.byKey(const ValueKey('product-lot'));
    expect(lot, findsOneWidget);
    await tester.tap(lot);
    await tester.pumpAndSettle();
    expect(find.text('Lote feria').hitTestable(), findsWidgets);
    expect(find.text('Lote depósito').hitTestable(), findsWidgets);

    await tester.enterText(lot, 'fer');
    await tester.pumpAndSettle();
    expect(find.text('Lote feria').hitTestable(), findsWidgets);
    expect(find.text('Lote depósito').hitTestable(), findsNothing);
  });

  testWidgets('owner form saves the typed lot', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'p-own'));
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('product-lot')),
      'Lote feria',
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-own')!.lotId, 'l1');
  });

  testWidgets('employee form hides the lot and keeps it on save', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'p-own', lotId: 'l1'));
    final session = await signedInMemberSession(role: CompanyRole.employee);
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('product-lot')), findsNothing);
    expect(find.byKey(const ValueKey('add-product-lot')), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-own')!.lotId, 'l1');
  });

  testWidgets('owner form replaces the lot already on the garment', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote viejo'));
    await store.upsertLot(testLot(id: 'l2', name: 'Lote nuevo'));
    await store.upsertProduct(testProduct(id: 'p-own', lotId: 'l1', stock: 4));
    final open = await seedTestOrder(
      store,
      product: store.productById('p-own')!,
    );
    expect(store.saveOrderStock(open.id), SaveStockResult.saved);
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('product-lot')),
      'Lote nuevo',
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    final saved = store.productById('p-own')!;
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
  });

  testWidgets('owner form keeps the selected lot when names match', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote feria'));
    await store.upsertLot(
      testLot(
        id: 'l2',
        name: 'Lote feria',
        createdAt: DateTime.utc(2026, 10, 2),
      ),
    );
    await store.upsertProduct(testProduct(id: 'p-own', lotId: 'l1', stock: 3));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('product-lot')));
    await tester.pumpAndSettle();
    final options = find.widgetWithText(InkWell, 'Lote feria');
    expect(options, findsNWidgets(2));
    final index = store
        .lotSuggestions('Lote feria')
        .indexWhere((lot) => lot.id == 'l2');
    await tester.tap(options.at(index));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-own')!.lotId, 'l2');
  });

  testWidgets('owner form explains when the garment is on several lots', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertLot(testLot(id: 'l1', name: 'Lote viejo'));
    await store.upsertLot(testLot(id: 'l2', name: 'Lote nuevo'));
    final received = DateTime.utc(2026, 3, 1);
    await store.upsertProduct(
      testProduct(id: 'p-own', lotId: 'l1', stock: 5).copyWith(
        variants: [
          ProductVariant(
            size: 'M',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 5,
            layers: [
              StockLayer(lotId: 'l1', quantity: 2, receivedAt: received),
              StockLayer(
                lotId: 'l2',
                quantity: 3,
                receivedAt: DateTime.utc(2026, 4, 1),
              ),
            ],
          ),
        ],
      ),
    );
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('product-lot')),
      'Lote nuevo',
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(
      find.text(
        'Esta prenda tiene unidades en más de un lote. El lote no se cambió.',
      ),
      findsOneWidget,
    );
    expect(store.productById('p-own')!.lotId, 'l1');
    expect(store.productById('p-own')!.unitsInLot('l1'), 2);
    expect(store.productById('p-own')!.unitsInLot('l2'), 3);
  });

  testWidgets('owner can create a lot from the product form', (tester) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'p-own'));
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-own', session: session),
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('add-product-lot')));
    await tester.tap(find.byKey(const ValueKey('add-product-lot')));
    await tester.pumpAndSettle();

    expect(find.text('Nuevo lote'), findsOneWidget);
    expect(find.text('El modo queda igual al de la prenda.'), findsOneWidget);
    expect(find.byKey(const ValueKey('lot-quantity')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('lot-name')),
      'Lote feria',
    );
    await tester.enterText(find.byKey(const ValueKey('lot-cost')), '40000');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('save-lot')));
    await tester.tap(find.byKey(const ValueKey('save-lot')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(store.lots, hasLength(1));
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('product-lot')))
          .controller
          ?.text,
      'Lote feria',
    );

    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    expect(store.productById('p-own')!.lotId, store.lots.single.id);
  });

  testWidgets('weight garment opens a kilo lot from the product form', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(
      testProduct(id: 'p-kg').copyWith(byWeight: true, weightKg: 4),
    );
    final session = await signedInOwnerSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      _formApp(store, productId: 'p-kg', session: session),
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('add-product-lot')));
    await tester.tap(find.byKey(const ValueKey('add-product-lot')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lot-weight')), findsOneWidget);
    expect(find.byKey(const ValueKey('lot-quantity')), findsNothing);
    expect(find.text('El modo queda igual al de la prenda.'), findsOneWidget);
  });

  testWidgets('a new weight garment saves kilos and a piece count', (
    tester,
  ) async {
    _setTallView(tester);
    final store = AppStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(_formApp(store));
    await tester.pump();

    await tester.enterText(_fieldWithHint('Ej. Campera de cuero'), 'Bulto');
    final price = _fieldWithHint('Ej. 12.500');
    await tester.ensureVisible(price);
    await tester.enterText(price, '10000');
    await tester.ensureVisible(find.text('Por kilo'));
    await tester.tap(find.text('Por kilo'));
    await tester.pump();

    final kilos = find.byKey(const ValueKey('product-weight'));
    await tester.ensureVisible(kilos);
    await tester.enterText(kilos, '12,5');
    final pieces = find.byKey(const ValueKey('product-piece-count'));
    await tester.ensureVisible(pieces);
    await tester.enterText(pieces, '24');
    await tester.ensureVisible(find.byKey(const ValueKey('save-product')));
    await tester.tap(find.byKey(const ValueKey('save-product')));
    await tester.pump();

    final saved = store.products.single;
    expect(saved.byWeight, isTrue);
    expect(saved.weightKg, 12.5);
    expect(saved.pieceCount, 24);
    expect(saved.sizes, isEmpty);
  });

  test('an order buys a weight garment by its piece count', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    final stamp = DateTime.utc(2026, 9, 11);
    await store.upsertProduct(
      Product(
        id: 'p-kg',
        name: 'Bulto',
        sku: 'B-1',
        brand: 'Test',
        price: 10000,
        images: const [],
        variants: [
          ProductVariant(
            size: Product.pieceSize,
            color: Product.pieceColor,
            stock: 5,
            layers: [StockLayer(lotId: 'lk', quantity: 5, receivedAt: stamp)],
          ),
        ],
        createdAt: stamp,
        updatedAt: stamp,
        byWeight: true,
        weightKg: 4,
      ),
    );
    final customer = await seedTestCustomer(store);
    final order = store.createOrder(customer);
    final product = store.productById('p-kg')!;

    expect(
      store.addToOrder(
        product,
        product.pieceVariant!,
        quantity: 2,
        orderId: order.id,
      ),
      isTrue,
    );
    expect(order.lines.single.quantity, 2);
    expect(
      store.addToOrder(
        product,
        product.pieceVariant!,
        quantity: 9,
        orderId: order.id,
      ),
      isTrue,
    );
    expect(order.lines.single.quantity, 5);
    expect(store.saveOrderStock(order.id), SaveStockResult.saved);
    expect(store.productById('p-kg')!.pieceCount, 0);
    expect(store.productById('p-kg')!.weightKg, 4);
  });
}

Uint8List _png({int width = 240, int height = 240}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, (x * 13) & 255, (y * 17) & 255, (x + y) & 255);
    }
  }
  return img.encodePng(image);
}
