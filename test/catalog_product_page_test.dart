import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/catalog_bindings.dart';
import 'package:store_app/data/product_share.dart';
import 'package:store_app/features/catalog/catalog_product_page.dart';
import 'package:store_app/models/company.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/widgets/product_image.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/fake_catalog_request_access.dart';
import 'fakes/fake_company_access.dart';
import 'fakes/fake_customer_access.dart';
import 'fakes/fake_order_access.dart';
import 'fakes/fake_product_access.dart';

const _images = ['gallery-one', 'gallery-two', 'gallery-three'];

void _setPhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

PageController _pagerController(WidgetTester tester) {
  return tester.widget<PageView>(find.byType(PageView)).controller!;
}

Future<CatalogBindings> _bindingsWithGallery() async {
  final companies = FakeCompanyAccess()
    ..companies['co1'] = Company(
      id: 'co1',
      name: 'Moda Stock',
      ownerId: 'u1',
      createdAt: DateTime.utc(2026, 9, 11),
    );
  final products = FakeProductAccess();
  await products.saveProduct('co1', testProduct().copyWith(images: _images));
  final bindings = CatalogBindings(
    companies: companies,
    products: products,
    customers: FakeCustomerAccess(),
    orders: FakeOrderAccess(),
    requests: FakeCatalogRequestAccess(),
  );
  await bindings.storeFor('co1').ready;
  return bindings;
}

Widget _app(CatalogBindings bindings, {ProductLinkSharer? shareProduct}) {
  final router = GoRouter(
    initialLocation: '/catalogo/co1/producto/p-test',
    routes: [
      GoRoute(
        path: '/catalogo/:companyId',
        builder: (_, _) => const SizedBox.shrink(),
        routes: [
          GoRoute(
            path: 'producto/:id',
            builder: (context, state) => CatalogProductPage(
              id: state.pathParameters['id']!,
              shareProduct: shareProduct ?? shareProductLink,
            ),
          ),
        ],
      ),
    ],
  );
  return Provider.value(
    value: bindings,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('client catalog swipe shows the next product image', (
    tester,
  ) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    expect(find.text('SKU: TST-0001-M-NEGRO'), findsOneWidget);
    final skuBox = tester.getRect(
      find.byKey(const ValueKey('catalog-product-sku')),
    );
    final priceBox = tester.getRect(find.text(r'$10.000'));
    expect(skuBox.left, greaterThan(priceBox.right));
    expect(skuBox.center.dy, closeTo(priceBox.center.dy, 8));
    expect(_pagerController(tester).page, 0);
    expect(
      find.byKey(ValueKey('product-pager-image-0-${_images[0]}')),
      findsOneWidget,
    );

    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();

    expect(_pagerController(tester).page, 1);
    final visible = tester.widget<ProductImage>(
      find.byKey(ValueKey('product-pager-image-1-${_images[1]}')),
    );
    expect(visible.path, _images[1]);
  });

  testWidgets('client catalog mouse drag shows the next product image', (
    tester,
  ) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(PageView),
      const Offset(-320, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(_pagerController(tester).page, 1);
  });

  testWidgets('client catalog tap on a thumbnail shows that image', (
    tester,
  ) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    final thumb = find.byKey(const ValueKey('product-gallery-thumb-2'));
    await tester.ensureVisible(thumb);
    await tester.tap(thumb);
    await tester.pumpAndSettle();

    expect(_pagerController(tester).page, 2);
    final visible = tester.widget<ProductImage>(
      find.byKey(ValueKey('product-pager-image-2-${_images[2]}')),
    );
    expect(visible.path, _images[2]);
  });

  testWidgets('client catalog tap on the main image opens a larger viewer', (
    tester,
  ) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey('product-pager-open-0-${_images[0]}')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('product-image-viewer')), findsOneWidget);
    expect(
      find.byKey(ValueKey('product-image-viewer-image-0-${_images[0]}')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('product-image-viewer-close')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('product-image-viewer')), findsNothing);
  });

  testWidgets('adding a garment shows a confirmation', (tester) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Agregar al pedido'));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('catalog-added-snackbar')),
      findsOneWidget,
    );
    expect(find.text('Agregamos Remera test al pedido.'), findsOneWidget);
    expect(bindings.storeFor('co1').cartCount, 1);
  });

  testWidgets('a garment hidden from the catalog looks out of stock', (
    tester,
  ) async {
    _setPhoneView(tester);
    final companies = FakeCompanyAccess()
      ..companies['co1'] = Company(
        id: 'co1',
        name: 'Moda Stock',
        ownerId: 'u1',
        createdAt: DateTime.utc(2026, 9, 11),
      );
    final products = FakeProductAccess();
    await products.saveProduct(
      'co1',
      testProduct().copyWith(images: _images, hiddenFromCatalog: true),
    );
    final bindings = CatalogBindings(
      companies: companies,
      products: products,
      customers: FakeCustomerAccess(),
      orders: FakeOrderAccess(),
      requests: FakeCatalogRequestAccess(),
    );
    await bindings.storeFor('co1').ready;
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    expect(find.text('Sin stock'), findsWidgets);
    expect(find.text('Agregar al pedido'), findsNothing);
    expect(find.text('Disponible'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Sin stock'),
    );
    expect(button.onPressed, isNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Sin stock'));
    await tester.pump();
    expect(bindings.storeFor('co1').cartCount, 0);
    expect(products.products['co1']!['p-test']!.stock, 10);
  });

  testWidgets('client catalog can add several sizes of the same color', (
    tester,
  ) async {
    _setPhoneView(tester);
    final stamp = DateTime.utc(2026, 9, 11);
    final companies = FakeCompanyAccess()
      ..companies['co1'] = Company(
        id: 'co1',
        name: 'Moda Stock',
        ownerId: 'u1',
        createdAt: stamp,
      );
    final products = FakeProductAccess();
    await products.saveProduct(
      'co1',
      testProduct().copyWith(
        variants: const [
          ProductVariant(
            size: 'L',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 4,
          ),
          ProductVariant(
            size: 'S',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 5,
          ),
          ProductVariant(
            size: 'M',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 3,
          ),
        ],
      ),
    );
    final bindings = CatalogBindings(
      companies: companies,
      products: products,
      customers: FakeCustomerAccess(),
      orders: FakeOrderAccess(),
      requests: FakeCatalogRequestAccess(),
    );
    addTearDown(bindings.dispose);
    await bindings.storeFor('co1').ready;
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    expect(find.text('Sin stock'), findsNothing);
    expect(find.text('Agregar al pedido'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'S'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'L'));
    await tester.pump();
    await tester.tap(find.text('Agregar al pedido'));
    await tester.pump();

    final store = bindings.storeFor('co1');
    expect(find.text('Sin stock'), findsNothing);
    expect(store.cartCount, 2);
    expect([for (final line in store.cartLines) line.variant.size], ['S', 'L']);
  });

  testWidgets('client catalog can share the product link', (tester) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    String? shared;

    await tester.pumpWidget(
      _app(
        bindings,
        shareProduct:
            ({
              required text,
              required url,
              required title,
              sharePositionOrigin,
            }) async {
              shared = url;
              expect(title, 'Remera test');
              expect(text, 'Remera test\n$url');
              return ProductShareOutcome.shared;
            },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('share-product')));
    await tester.pump();

    expect(shared, 'https://app.modastore.org/catalogo/co1/producto/p-test');
  });

  testWidgets('client catalog hides a single size without an equivalent', (
    tester,
  ) async {
    _setPhoneView(tester);
    final bindings = await _bindingsWithGallery();
    addTearDown(bindings.dispose);
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    expect(find.text('Talle'), findsNothing);
    expect(find.text('M'), findsWidgets);
    expect(find.text('Talle en prenda'), findsNothing);
    expect(find.text('Talle equivalente'), findsNothing);
  });

  testWidgets('client catalog keeps both sizes when an equivalent differs', (
    tester,
  ) async {
    _setPhoneView(tester);
    final companies = FakeCompanyAccess()
      ..companies['co1'] = Company(
        id: 'co1',
        name: 'Moda Stock',
        ownerId: 'u1',
        createdAt: DateTime.utc(2026, 9, 11),
      );
    final products = FakeProductAccess();
    await products.saveProduct(
      'co1',
      testProduct().copyWith(
        variants: const [
          ProductVariant(
            size: 'M',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 4,
          ),
          ProductVariant(
            size: 'L',
            color: 'Negro',
            colorHex: '#1E1E1E',
            stock: 2,
          ),
        ],
        equivalentSizes: const {'M': '38', 'L': '42'},
      ),
    );
    final bindings = CatalogBindings(
      companies: companies,
      products: products,
      customers: FakeCustomerAccess(),
      orders: FakeOrderAccess(),
      requests: FakeCatalogRequestAccess(),
    );
    addTearDown(bindings.dispose);
    await bindings.storeFor('co1').ready;
    await tester.pumpWidget(_app(bindings));
    await tester.pumpAndSettle();

    expect(find.text('En prenda'), findsOneWidget);
    expect(find.text('Equivalente'), findsOneWidget);
    expect(find.text('Talle en prenda'), findsNothing);
    expect(find.text('Talle equivalente'), findsNothing);
    expect(find.text('Talle'), findsNothing);
    final garment = tester.getRect(find.text('M'));
    final equivalent = tester.getRect(find.text('38'));
    expect(equivalent.top, greaterThan(garment.top));
    expect(equivalent.center.dx, closeTo(garment.center.dx, 1));
  });
}
