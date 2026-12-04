import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/features/stock/product_table.dart';
import 'package:store_app/models/filters.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/theme/app_theme.dart';
import 'package:store_app/theme/tokens.dart';
import 'package:store_app/widgets/product_card.dart';
import 'package:store_app/widgets/size_chip_line.dart';

import 'fakes/catalog_harness.dart';

void main() {
  test('stock lists garments by update date', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-old', name: 'Remera vieja', sku: 'OLD-0001'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await store.upsertProduct(
      testProduct(id: 'p-new', name: 'Remera nueva', sku: 'NEW-0001'),
    );

    expect(store.filteredProducts.map((p) => p.id), ['p-new', 'p-old']);

    store.updateVariantStock('p-old', 'M', 'Negro', stock: 4);
    expect(store.filteredProducts.map((p) => p.id), ['p-old', 'p-new']);
  });

  test('stock lists out of stock garments last', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-in', name: 'Remera lisa'));
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );

    expect(store.filteredProducts.map((p) => p.id), ['p-in', 'p-out']);
  });

  test('stock search by name shows out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-in', name: 'Remera lisa'));
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );

    store.setSearch('remera');
    expect(store.filteredProducts.map((p) => p.id), ['p-in', 'p-out']);
  });

  test('stock search by code shows out of stock garments', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-in', name: 'Jean oscuro'));
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );

    store.setSearch('out-0001');
    expect(store.filteredProducts.map((p) => p.id), ['p-out']);
  });

  test('stock search matches a size only when it is written exactly', () async {
    final store = AppStore();
    await store.upsertProduct(
      _sizedProduct('p-xxl', {'XXL': 2}, name: 'Campera norte', sku: 'A-100'),
    );
    await store.upsertProduct(
      _sizedProduct('p-xl', {'XL': 2}, name: 'Campera sur', sku: 'A-200'),
    );
    await store.upsertProduct(
      _sizedProduct('p-l', {'L': 2}, name: 'Campera este', sku: 'A-300'),
    );

    store.setSearch('xxl');
    expect(store.filteredProducts.map((p) => p.id), ['p-xxl']);

    store.setSearch('XXL');
    expect(store.filteredProducts.map((p) => p.id), ['p-xxl']);

    store.setSearch('xxle');
    expect(store.filteredProducts, isEmpty);

    store.setSearch('XL');
    expect(store.filteredProducts.map((p) => p.id), ['p-xl']);

    store.setSearch('L');
    expect(store.filteredProducts.map((p) => p.id), ['p-l']);
  });

  test('searching a size acts like selecting that size filter', () async {
    final store = AppStore();
    await store.upsertProduct(
      _sizedProduct('p-s', {'S': 4, 'M': 1}, name: 'Solero', sku: 'B-1'),
    );
    await store.upsertProduct(
      _sizedProduct(
        'p-gap',
        {'S': 0, 'M': 3, 'L': 2},
        name: 'Camisa',
        sku: 'B-2',
      ),
    );
    await store.upsertProduct(
      _sizedProduct('p-other', {'M': 5}, name: 'Sueter', sku: 'B-3'),
    );

    store.setSearch('s');
    final bySearch = store.filteredProducts.map((p) => p.id).toList();
    expect(bySearch, ['p-s', 'p-gap']);
    expect(store.focusedSizes, {'S'});

    store.setSearch('');
    store.applyFilters(const ProductFilters(sizes: {'S'}));
    expect(store.filteredProducts.map((p) => p.id).toList(), bySearch);
    expect(store.focusedSizes, {'S'});
  });

  test('stock search by brand keeps out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-in', name: 'Jean oscuro', brand: 'Urban'),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p-out',
        name: 'Remera vieja',
        sku: 'OUT-0001',
        brand: 'Urban',
        stock: 0,
      ),
    );

    store.setSearch('urban');
    expect(store.filteredProducts.map((p) => p.id), ['p-in', 'p-out']);
  });

  test('stock category filter keeps matching out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-in', name: 'Remera lisa'));
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p-jean',
        name: 'Jean vacio',
        sku: 'JN-0001',
        category: ApparelCategory.jeans,
        stock: 0,
      ),
    );

    store.selectChipCategory(ApparelCategory.remeras);
    expect(store.filteredProducts.map((p) => p.id), ['p-in', 'p-out']);
  });

  test('stock brand filter keeps matching out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-in', name: 'Jean oscuro', brand: 'Urban'),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p-out',
        name: 'Remera vieja',
        sku: 'OUT-0001',
        brand: 'Urban',
        stock: 0,
      ),
    );
    await store.upsertProduct(
      testProduct(
        id: 'p-other',
        name: 'Buzo vacio',
        sku: 'BZ-0001',
        brand: 'Otra',
        stock: 0,
      ),
    );

    store.applyFilters(const ProductFilters(brands: {'Urban'}));
    expect(store.filteredProducts.map((p) => p.id), ['p-in', 'p-out']);
  });

  test('stock sort still leaves out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(
      testProduct(id: 'p-high', name: 'Zeta', stock: 20),
    );
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Alfa', sku: 'OUT-0001', stock: 0),
    );

    store.setSort(StockSort.name);
    expect(store.filteredProducts.map((p) => p.id), ['p-high', 'p-out']);

    store.setSort(StockSort.stockAsc);
    expect(store.filteredProducts.map((p) => p.id), ['p-high', 'p-out']);
  });

  test('stock low stock filter keeps out of stock last', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-ok', name: 'Remera lisa'));
    await store.upsertProduct(
      testProduct(id: 'p-low', name: 'Remera poca', sku: 'LOW-0001', stock: 2),
    );
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );

    store.applyFilters(const ProductFilters(onlyLowStock: true));
    expect(store.filteredProducts.map((p) => p.id), ['p-low', 'p-out']);
  });

  test('stock low stock filter can also include out of stock', () async {
    final store = AppStore();
    await store.upsertProduct(testProduct(id: 'p-ok', name: 'Remera lisa'));
    await store.upsertProduct(
      testProduct(id: 'p-low', name: 'Remera poca', sku: 'LOW-0001', stock: 2),
    );
    await store.upsertProduct(
      testProduct(id: 'p-out', name: 'Remera vieja', sku: 'OUT-0001', stock: 0),
    );

    store.applyFilters(
      const ProductFilters(onlyLowStock: true, includeOutOfStock: true),
    );
    expect(store.filteredProducts.map((p) => p.id), ['p-low', 'p-out']);
  });

  testWidgets('out of stock card shows a red indicator', (tester) async {
    final product = testProduct(name: 'Remera vieja', stock: 0);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 360,
            child: ProductCard(product: product, onTap: () {}),
          ),
        ),
      ),
    );

    expect(find.text('Sin stock'), findsWidgets);
    final ink = tester.widget<Ink>(find.byType(Ink));
    final border = (ink.decoration! as BoxDecoration).border! as Border;
    expect(border.top.color, AppColors.stockLow);
  });

  testWidgets('weight card badge shows units and kilos', (tester) async {
    final product = testProduct().copyWith(
      byWeight: true,
      weightKg: 12.5,
      variants: const [
        ProductVariant(
          size: Product.pieceSize,
          color: Product.pieceColor,
          stock: 8,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 360,
            child: ProductCard(product: product, onTap: () {}),
          ),
        ),
      ),
    );

    expect(find.text('8 x 12,5 Kg'), findsOneWidget);
  });

  testWidgets('stock table marks out of stock rows in red', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: AppStore(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProductTable(
              products: [testProduct(name: 'Remera vieja', stock: 0)],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sin stock'), findsWidgets);
    expect(find.text('Bajo stock'), findsNothing);
    expect(find.text('Disponible'), findsNothing);
    final label = tester.widget<Text>(find.text('Sin stock').first);
    expect(label.style?.color, AppColors.stockLow);
  });

  test(
    'size filter keeps garments whose selected size is gone at the end',
    () async {
      final store = AppStore();
      await store.upsertProduct(_sizedProduct('p-s', {'S': 4, 'M': 2}));
      await store.upsertProduct(
        _sizedProduct('p-gap', {'S': 0, 'M': 3, 'L': 2}),
      );
      await store.upsertProduct(_sizedProduct('p-other', {'M': 5}));

      store.applyFilters(const ProductFilters(sizes: {'S'}));
      expect(store.filteredProducts.map((p) => p.id), ['p-s', 'p-gap']);

      store.setSort(StockSort.name);
      expect(store.filteredProducts.map((p) => p.id), ['p-s', 'p-gap']);
    },
  );

  test(
    'size filter stays in place when another selected size still has stock',
    () async {
      final store = AppStore();
      await store.upsertProduct(_sizedProduct('p-both', {'S': 2, 'M': 2}));
      await store.upsertProduct(
        _sizedProduct('p-only-m', {'S': 0, 'M': 4, 'L': 1}),
      );
      await store.upsertProduct(
        _sizedProduct('p-none', {'S': 0, 'M': 0, 'L': 6}),
      );

      store.applyFilters(const ProductFilters(sizes: {'S', 'M'}));
      store.setSort(StockSort.name);
      expect(store.filteredProducts.map((p) => p.id), [
        'p-both',
        'p-only-m',
        'p-none',
      ]);
    },
  );

  testWidgets('card marks the filtered size that is out of stock', (
    tester,
  ) async {
    final product = _sizedProduct('p-gap', {'S': 0, 'M': 3, 'L': 2});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 220,
            height: 360,
            child: ProductCard(
              product: product,
              filteredSizes: const {'S'},
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sin stock en S'), findsWidgets);
    final ink = tester.widget<Ink>(find.byType(Ink));
    final border = (ink.decoration! as BoxDecoration).border! as Border;
    expect(border.top.color, AppColors.stockGap);
    expect(
      tester
          .widgetList<Text>(find.text('Sin stock en S'))
          .any((text) => text.style?.color == AppColors.stockGap),
      isTrue,
    );
  });

  testWidgets('stock table marks a filtered size that is out of stock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: AppStore(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProductTable(
              products: [
                _sizedProduct('p-gap', {'S': 0, 'M': 3}),
              ],
              filteredSizes: const {'S'},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sin stock en S'), findsWidgets);
    final label = tester.widget<Text>(find.text('Sin stock en S').first);
    expect(label.style?.color, AppColors.stockGap);
  });

  test('onlySizeInStock is the single size that still has units', () {
    expect(_sizedProduct('p-m', {'M': 3}).sizesInStock, ['M']);
    expect(_sizedProduct('p-m', {'M': 3}).onlySizeInStock, 'M');
    expect(_sizedProduct('p-gap', {'S': 0, 'M': 4}).sizesInStock, ['M']);
    expect(_sizedProduct('p-gap', {'S': 0, 'M': 4}).onlySizeInStock, 'M');
    expect(_sizedProduct('p-both', {'S': 1, 'L': 2}).onlySizeInStock, isNull);
    expect(_sizedProduct('p-both', {'S': 1, 'L': 2}).sizesInStock, ['S', 'L']);
    expect(_sizedProduct('p-out', {'S': 0, 'M': 0}).onlySizeInStock, isNull);
  });

  testWidgets('card names the only size that still has stock', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 220,
            height: 360,
            child: ProductCard(
              product: _sizedProduct('p-m', {'M': 3}),
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('M · 3 u.'), findsOneWidget);
    final size = tester.widget<Text>(find.text('M · 3 u.')).textSpan!;
    expect(
      (size as TextSpan).children!.first.style?.fontWeight,
      FontWeight.w700,
    );
  });

  testWidgets('card keeps the missing-size warning and names the size left', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 220,
            height: 360,
            child: ProductCard(
              product: _sizedProduct('p-gap', {'S': 0, 'M': 3}),
              filteredSizes: const {'S'},
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sin stock en S'), findsWidgets);
    expect(find.text('M · 3 u.'), findsOneWidget);
  });

  testWidgets('card does not name a size when several still have stock', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 220,
            height: 360,
            child: ProductCard(
              product: _sizedProduct('p-both', {'S': 2, 'M': 3}),
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('5 u.'), findsOneWidget);
    expect(find.textContaining('·'), findsNothing);
  });

  testWidgets('inventory card shows sizes instead of the unit count', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 360,
            child: ProductCard(
              product: _sizedProduct('p-sizes', {'S': 2, 'M': 3, 'L': 1}),
              showSizeChips: true,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('S'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('L'), findsOneWidget);
    expect(find.text('+'), findsNothing);
    expect(find.text('Negro'), findsNothing);
    expect(find.textContaining('u.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inventory card keeps sizes on one line and ends with plus', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 150,
            height: 360,
            child: ProductCard(
              product: _sizedProduct('p-many', {
                'S': 1,
                'M': 1,
                'L': 1,
                'XL': 1,
                'XXL': 1,
                'XXXL': 1,
              }),
              showSizeChips: true,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('+'), findsOneWidget);
    expect(find.text('XXXL'), findsNothing);
    expect(find.text('Negro'), findsNothing);
    expect(find.textContaining('u.'), findsNothing);
    final line = tester.getSize(find.byType(SizeChipLine));
    expect(line.height, lessThan(28));
    expect(tester.takeException(), isNull);
  });

  testWidgets('stock table names the only size that still has stock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: AppStore(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProductTable(
              products: [
                _sizedProduct('p-m', {'M': 9}),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('M · 9'), findsOneWidget);
    final size = tester.widget<Text>(find.text('M · 9')).textSpan!;
    expect(
      (size as TextSpan).children!.first.style?.fontWeight,
      FontWeight.w700,
    );
    expect(find.text('Stock: 9'), findsNothing);
    expect(find.text('Disponible'), findsOneWidget);
  });

  testWidgets(
    'stock table keeps the missing-size warning and names the size left',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: AppStore(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ProductTable(
                products: [
                  _sizedProduct('p-gap', {'S': 0, 'M': 4, 'L': 0}),
                ],
                filteredSizes: const {'S'},
              ),
            ),
          ),
        ),
      );

      expect(find.text('M · 4'), findsOneWidget);
      expect(find.text('Sin stock en S'), findsWidgets);
      expect(find.text('Stock: 4'), findsNothing);
    },
  );

  testWidgets(
    'stock table does not name a size when several still have stock',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: AppStore(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: ProductTable(
                products: [
                  _sizedProduct('p-both', {'S': 2, 'M': 3}),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Stock: 5'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
    },
  );
}

Product _sizedProduct(
  String id,
  Map<String, int> stockBySize, {
  String? name,
  String? sku,
}) {
  final stamp = DateTime.utc(2026, 9, 11);
  return Product(
    id: id,
    name: name ?? id,
    sku: sku ?? id,
    category: ApparelCategory.remeras,
    brand: 'Test',
    price: 1000,
    images: const [],
    variants: [
      for (final entry in stockBySize.entries)
        ProductVariant(
          size: entry.key,
          color: 'Negro',
          colorHex: '#1E1E1E',
          stock: entry.value,
        ),
    ],
    createdAt: stamp,
    updatedAt: stamp,
  );
}
