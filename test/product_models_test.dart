import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/models/filters.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/models/product_filter.dart';
import 'package:store_app/models/stock_layer.dart';
import 'package:store_app/models/sync_record.dart';

import 'fakes/catalog_harness.dart';
import 'fakes/fake_product_access.dart';

void main() {
  final stamp = DateTime.utc(2026, 9, 11, 12);

  test('SyncRecord map always includes id and clock fields', () {
    final record = SyncRecord(id: 'p1', createdAt: stamp, updatedAt: stamp);
    expect(record.toMap(), {
      'id': 'p1',
      'createdAt': '2026-09-11T12:00:00.000Z',
      'updatedAt': '2026-09-11T12:00:00.000Z',
      'deletedAt': null,
    });
    expect(record.isDeleted, isFalse);
  });

  test('Product.fromMap reads sync fields from the document', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.id, 'p1');
    expect(product.createdAt, stamp);
    expect(product.updatedAt, stamp);
    expect(product.deletedAt, isNull);
    expect(product.toMap()['id'], 'p1');
    expect(product.toMap().containsKey('deletedAt'), isTrue);
    expect(product.category, ApparelCategory.remeras);
    expect(product.audience, isNull);
  });

  test('Product.fromMap treats an empty audience as optional', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'audience': '',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.audience, isNull);
    expect(product.audienceLabel, '');
    expect(product.toMap()['audience'], '');
  });

  test('Product.fromMap reads a stored audience', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'audience': 'mujer',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.audience, ApparelAudience.mujer);
    expect(product.audienceLabel, 'Mujer');
    expect(product.toMap()['audience'], 'mujer');
  });

  test('audience includes baby and youth', () {
    expect(ApparelAudience.fromStorage('bebe').label, 'Bebé');
    expect(ApparelAudience.fromStorage('juvenil').label, 'Juvenil');
    expect(
      [for (final audience in ApparelAudience.values) audience.label],
      containsAll(['Hombre', 'Mujer', 'Infantil', 'Bebé', 'Juvenil', 'Unisex']),
    );
  });

  test('Product.fromMap treats an empty category as optional', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': '',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.category, isNull);
    expect(product.categoryLabel, '');
    expect(product.toMap()['category'], '');
  });

  test('ApparelCategory.match finds a label ignoring case', () {
    expect(ApparelCategory.match('remeras'), ApparelCategory.remeras);
    expect(ApparelCategory.match('Remeras'), ApparelCategory.remeras);
    expect(ApparelCategory.match(''), isNull);
    expect(ApparelCategory.tryFromStorage(''), isNull);
  });

  test('ApparelCategory keeps an unknown label as a custom category', () {
    final category = ApparelCategory.fromStorage('Pantalones cargo');
    expect(category.isCustom, isTrue);
    expect(category.label, 'Pantalones cargo');
    expect(ApparelCategory.resolve('Pantalones cargo'), category);
    expect(ApparelCategory.resolve('Remeras'), ApparelCategory.remeras);
    expect(ApparelCategory.resolve(''), isNull);
  });

  test('Product.fromMap keeps a custom category label', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Cargo',
      'sku': 'CG-1',
      'category': 'Pantalones cargo',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.category?.isCustom, isTrue);
    expect(product.categoryLabel, 'Pantalones cargo');
    expect(product.toMap()['category'], 'Pantalones cargo');
  });

  test('garment swatches are common distinct colors', () {
    final names = [for (final color in Swatches.all) color.name];
    expect(Swatches.all.length, greaterThanOrEqualTo(12));
    expect(names.toSet().length, Swatches.all.length);
    expect(
      names,
      containsAll(['Negro', 'Blanco', 'Gris', 'Beige', 'Chocolate']),
    );
    expect(
      names,
      containsAll([
        'Celeste',
        'Violeta',
        'Hueso',
        'Gris oscuro',
        'Naranja',
        'Militar',
        'Caqui',
      ]),
    );
    expect(Swatches.celeste.isCustom, isFalse);
    expect(Swatches.violeta.isCustom, isFalse);
    expect(Swatches.hueso.isCustom, isFalse);
    expect(Swatches.grisOscuro.isCustom, isFalse);
    expect(Swatches.naranja.isCustom, isFalse);
    expect(Swatches.militar.isCustom, isFalse);
    expect(Swatches.caqui.isCustom, isFalse);
    expect(names, isNot(contains('Óxido')));
    expect(names, isNot(contains('Terracota')));
    expect(names, isNot(contains('Crudo')));
    expect(names, isNot(contains('Mostaza')));
    expect(Swatches.chocolate.isCustom, isFalse);
    expect(Swatches.resolve('Lila').isCustom, isTrue);
    expect(Swatches.resolve('Negro'), Swatches.negro);
  });

  test('categories split clothing from footwear', () {
    expect(ApparelCategory.remeras.line, ApparelLine.ropa);
    expect(ApparelCategory.zapatillas.line, ApparelLine.calzado);
    expect(ApparelCategory.pantuflas.line, ApparelLine.calzado);
    expect(ApparelCategory.botas.label, 'Botas');
    expect(
      ApparelCategory.forLine(ApparelLine.calzado),
      containsAll([
        ApparelCategory.zapatillas,
        ApparelCategory.botas,
        ApparelCategory.pantuflas,
      ]),
    );
    expect(
      ApparelCategory.forLine(ApparelLine.ropa),
      isNot(contains(ApparelCategory.zapatillas)),
    );
    expect(
      ApparelCategory.forLine(ApparelLine.ropa).length,
      greaterThanOrEqualTo(20),
    );
  });

  test('mergeVisible keeps used categories and custom extras', () {
    expect(
      ApparelCategory.mergeVisible(
        predefined: ApparelCategory.values,
        used: const [ApparelCategory.jeans, ApparelCategory.remeras],
      ),
      [ApparelCategory.remeras, ApparelCategory.jeans],
    );
    expect(
      ApparelCategory.mergeVisible(
        predefined: ApparelCategory.forLine(ApparelLine.calzado),
        used: [
          ApparelCategory.remeras,
          ApparelCategory.custom('Pantalones cargo'),
          ApparelCategory.botas,
        ],
      ),
      [ApparelCategory.botas, ApparelCategory.custom('Pantalones cargo')],
    );
    expect(
      ApparelCategory.mergeChoices(
        predefined: ApparelCategory.forLine(ApparelLine.calzado),
        used: [ApparelCategory.custom('Pantalones cargo')],
      ),
      containsAll([
        ApparelCategory.zapatillas,
        ApparelCategory.custom('Pantalones cargo'),
      ]),
    );
    expect(
      ApparelCategory.mergeVisible(
        predefined: ApparelCategory.values,
        used: const [
          ApparelCategory.remeras,
          ApparelCategory.jeans,
          ApparelCategory.jeans,
          ApparelCategory.musculosas,
        ],
      ),
      [
        ApparelCategory.jeans,
        ApparelCategory.remeras,
        ApparelCategory.musculosas,
      ],
    );
  });

  test('equivalent size falls back to the garment size', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
        {'size': 'L', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 2},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.equivalentSizes, isEmpty);
    expect(product.equivalentSizeFor('M'), 'M');
    expect(product.equivalentSizeFor('L'), 'L');
    expect(product.equivalentSizeLabel, 'M / L');
    expect(product.equivalentMatchesGarmentSize, isTrue);
    expect(product.showsSizeSummary, isTrue);
    expect(product.toMap()['equivalentSizes'], isEmpty);
  });

  test('Product.fromMap reads stored equivalent sizes', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'equivalentSizes': {'M': '38', 'L': '  '},
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
        {'size': 'L', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 2},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.equivalentSizeFor('M'), '38');
    expect(product.equivalentSizeFor('L'), 'L');
    expect(product.equivalentSizeLabel, '38 / L');
    expect(product.equivalentMatchesGarmentSize, isFalse);
    expect(product.showsSizeSummary, isTrue);
    expect(product.toMap()['equivalentSizes'], {'M': '38'});
  });

  test('garment sizes sort ascending and keep equivalent pairs', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'equivalentSizes': {'L': '42', 'XXS': '34', 'M': '38', 'XL': '44'},
      'variants': [
        {'size': 'L', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 2},
        {'size': 'XXS', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 1},
        {'size': 'XL', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 3},
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.sizes, ['XXS', 'M', 'L', 'XL']);
    expect(product.sizeLabel, 'XXS / M / L / XL');
    expect(product.equivalentSizeLabel, '34 / 38 / 42 / 44');
  });

  test('equivalent sizes follow the garment pair, not their own order', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'equivalentSizes': {'S': '40', 'M': '36', 'L': '38'},
      'variants': [
        {'size': 'L', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 2},
        {'size': 'S', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 1},
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.sizeLabel, 'S / M / L');
    expect(product.equivalentSizeLabel, '40 / 36 / 38');
  });

  test('numeric garment sizes sort ascending', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Zapatilla',
      'sku': 'ZP-1',
      'category': 'zapatillas',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'equivalentSizes': {'42': '10', '36': '6', '38': '8'},
      'variants': [
        {'size': '42', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 2},
        {'size': '36', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 1},
        {'size': '38', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.sizes, ['36', '38', '42']);
    expect(product.equivalentSizeLabel, '6 / 8 / 10');
  });

  test('garment sizes are common distinct values', () {
    expect(ApparelSizes.all.length, greaterThanOrEqualTo(12));
    expect(ApparelSizes.all.toSet().length, ApparelSizes.all.length);
    expect(
      ApparelSizes.all,
      containsAll(['XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', 'Talle único']),
    );
    expect(ApparelSizes.all.take(6).toList(), [
      'XXS',
      'XS',
      'S',
      'M',
      'L',
      'XL',
    ]);
    expect(ApparelSizes.isCustom('M'), isFalse);
    expect(ApparelSizes.isCustom('44'), isTrue);
    expect(ApparelSizes.resolve('M'), 'M');
    expect(ApparelSizes.resolve('Oversize'), 'Oversize');
    expect(ApparelSizes.resolve('Único'), 'Talle único');
    expect(ApparelSizes.resolve('talle unico'), 'Talle único');
    expect(ApparelSizes.isCustom('Único'), isFalse);
  });

  test('upsert writes products with sync fields', () async {
    final access = FakeProductAccess();
    final store = AppStore(products: access);
    addTearDown(store.dispose);
    store.bindCompany('co1');
    final product = testProduct();
    await store.upsertProduct(product);
    final saved = access.products['co1']![product.id]!;
    expect(
      saved.toMap().keys,
      containsAll(['id', 'createdAt', 'updatedAt', 'deletedAt']),
    );
    expect(saved.id, product.id);
    expect(saved.deletedAt, isNull);
    expect(saved.createdAt, product.createdAt);
  });

  test('Product.fromMap reads an assigned lot id', () {
    final product = Product.fromMap('p1', {
      'id': 'p1',
      'name': 'Remera',
      'sku': 'RM-1',
      'category': 'remeras',
      'brand': 'Test',
      'price': 10000,
      'images': <String>[],
      'variants': [
        {'size': 'M', 'color': 'Negro', 'colorHex': '#1E1E1E', 'stock': 4},
      ],
      'status': 'activo',
      'lotId': 'l1',
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
      'deletedAt': null,
    });
    expect(product.lotId, 'l1');
    expect(product.hasLot, isTrue);
    expect(product.toMap()['lotId'], 'l1');
    expect(product.byWeight, isFalse);
    expect(product.weightKg, 0);
    expect(product.sizeRange, isEmpty);
    expect(product.toMap().containsKey('byWeight'), isFalse);
    expect(product.hiddenFromCatalog, isFalse);
    expect(product.toMap().containsKey('hiddenFromCatalog'), isFalse);
  });

  test('hiding a garment from the catalog only changes the client view', () {
    final product = testProduct(stock: 6).copyWith(hiddenFromCatalog: true);
    final stored = Product.fromMap(product.id, product.toMap());

    expect(stored.hiddenFromCatalog, isTrue);
    expect(stored.toMap()['hiddenFromCatalog'], isTrue);
    expect(stored.stock, 6);
    expect(stored.isOutOfStock, isFalse);

    final client = stored.forClientCatalog;
    expect(client.isOutOfStock, isTrue);
    expect(client.stock, 0);
    expect(client.sizes, stored.sizes);
    expect(client.colors, stored.colors);
    expect(stored.stock, 6);

    final weight = Product(
      id: 'p-kg',
      name: 'Bulto',
      sku: 'B-1',
      brand: 'Test',
      price: 10000,
      images: const [],
      variants: const [],
      createdAt: stamp,
      updatedAt: stamp,
      byWeight: true,
      weightKg: 4,
      hiddenFromCatalog: true,
    );
    expect(weight.isOutOfStock, isFalse);
    expect(weight.forClientCatalog.weightKg, 0);
    expect(weight.forClientCatalog.isOutOfStock, isTrue);
    expect(weight.weightKg, 4);
  });

  test('a weight garment stores kilos and an optional size range', () {
    final product = Product(
      id: 'p1',
      name: 'Bulto',
      sku: 'B-1',
      brand: 'Test',
      price: 10000,
      images: const [],
      variants: const [],
      createdAt: stamp,
      updatedAt: stamp,
      byWeight: true,
      weightKg: 12.5,
      sizeRange: ' S - XXL ',
      lotId: 'lk',
    );
    final stored = Product.fromMap(product.id, {
      ...product.toMap(),
      'sizeRange': ' S - XXL ',
    });
    expect(stored.byWeight, isTrue);
    expect(stored.weightKg, 12.5);
    expect(stored.sizeRange, 'S - XXL');
    expect(stored.variants, isEmpty);
    expect(stored.lotId, 'lk');
    expect(stored.isOutOfStock, isFalse);
    expect(stored.toMap()['byWeight'], isTrue);
    expect(stored.toMap()['weightKg'], 12.5);
    expect(stored.toMap()['sizeRange'], 'S - XXL');
  });

  test('a weight garment stores a piece count for the purchase', () {
    final product = Product(
      id: 'p1',
      name: 'Bulto',
      sku: 'B-1',
      brand: 'Test',
      price: 10000,
      images: const [],
      variants: const [
        ProductVariant(
          size: Product.pieceSize,
          color: Product.pieceColor,
          stock: 8,
        ),
      ],
      createdAt: stamp,
      updatedAt: stamp,
      byWeight: true,
      weightKg: 12.5,
    );
    final stored = Product.fromMap(product.id, product.toMap());

    expect(stored.pieceCount, 8);
    expect(stored.pieceVariant?.stock, 8);
    expect(stored.sizes, isEmpty);
    expect(stored.colors, isEmpty);
    expect(stored.variantSku(stored.pieceVariant!), 'B-1');

    final hidden = stored.copyWith(hiddenFromCatalog: true).forClientCatalog;
    expect(hidden.pieceCount, 0);
    expect(hidden.weightKg, 0);
    expect(stored.pieceCount, 8);
    expect(stored.weightKg, 12.5);
  });

  test('sale price counts only as a discount and round-trips', () {
    final offer = testProduct(price: 15000, salePrice: 10000);
    expect(offer.onSale, isTrue);
    expect(offer.sellingPrice, 10000);
    expect(offer.toMap()['salePrice'], 10000);

    final stored = Product.fromMap(offer.id, offer.toMap());
    expect(stored.salePrice, 10000);
    expect(stored.onSale, isTrue);
    expect(stored.sellingPrice, 10000);

    final cleared = offer.copyWith(clearSalePrice: true);
    expect(cleared.onSale, isFalse);
    expect(cleared.sellingPrice, 15000);
    expect(cleared.toMap().containsKey('salePrice'), isFalse);

    final base = testProduct(price: 15000).toMap();
    for (final raw in [0, 15000, 20000, -1]) {
      final ignored = Product.fromMap('p-sale', {...base, 'salePrice': raw});
      expect(ignored.salePrice, isNull);
      expect(ignored.onSale, isFalse);
      expect(ignored.sellingPrice, 15000);
    }

    final missing = Product.fromMap('p-sale', base);
    expect(missing.onSale, isFalse);
    expect(missing.toMap().containsKey('salePrice'), isFalse);
  });

  test('a dollar price round-trips and an old price stays in pesos', () {
    final pesos = testProduct(price: 1500);
    expect(pesos.priceCurrency, MoneyCurrency.ars);
    expect(pesos.toMap().containsKey('priceCurrency'), isFalse);
    expect(
      Product.fromMap(pesos.id, pesos.toMap()).priceCurrency,
      MoneyCurrency.ars,
    );

    final dollars = pesos.copyWith(
      price: 1,
      salePrice: 0.8,
      priceCurrency: MoneyCurrency.usd,
    );
    expect(dollars.onSale, isTrue);
    final stored = Product.fromMap(dollars.id, dollars.toMap());
    expect(stored.price, 1);
    expect(stored.salePrice, 0.8);
    expect(stored.priceCurrency, MoneyCurrency.usd);
    expect(stored.toMap()['priceCurrency'], 'usd');
    expect(
      stored.sellingQuote.amountIn(MoneyCurrency.ars, currentRate: 1500),
      1200,
    );
    expect(
      stored.listQuote.amountIn(MoneyCurrency.ars, currentRate: 1600),
      1600,
    );
    expect(stored.listQuote.amountIn(MoneyCurrency.usd, currentRate: 1600), 1);
    expect(
      stored.listQuote.amountIn(MoneyCurrency.ars, currentRate: 1500),
      1500,
    );
  });

  test('sale filter and price range use the selling price', () {
    final sale = testProduct(id: 'sale', price: 15000, salePrice: 8000);
    final regular = testProduct(id: 'regular', sku: 'TST-0002', price: 9000);

    bool match(Product product, ProductFilters filters) {
      return matchesProductFilters(
        product: product,
        searchQuery: '',
        visibleCategories: const [ApparelCategory.remeras],
        visibleAudiences: const [],
        filters: filters,
      );
    }

    expect(match(sale, const ProductFilters(onlyOnSale: true)), isTrue);
    expect(match(regular, const ProductFilters(onlyOnSale: true)), isFalse);
    expect(const ProductFilters(onlyOnSale: true).isEmpty, isFalse);
    expect(const ProductFilters(onlyOnSale: true).activeCount, 1);
    expect(const ProductFilters(onlyWithoutLot: true).isEmpty, isFalse);
    expect(const ProductFilters(onlyWithoutLot: true).activeCount, 1);
    expect(match(sale, const ProductFilters(minPrice: 9000)), isFalse);
    expect(match(sale, const ProductFilters(maxPrice: 8000)), isTrue);
    expect(
      match(regular, const ProductFilters(minPrice: 9000, maxPrice: 9000)),
      isTrue,
    );
  });

  test('without-lot filter keeps garments that have no lot', () async {
    final open = testProduct(id: 'open', name: 'Sin lote');
    final assigned = testProduct(
      id: 'assigned',
      sku: 'TST-0002',
      name: 'Con lote',
      lotId: 'l1',
    );
    final layered = testProduct(id: 'layered', sku: 'TST-0003').copyWith(
      variants: [
        ProductVariant(
          size: 'M',
          color: 'Negro',
          colorHex: '#1E1E1E',
          stock: 2,
          layers: [StockLayer(lotId: 'l1', quantity: 2, receivedAt: stamp)],
        ),
      ],
    );
    final unassignedLayers =
        testProduct(id: 'layers-open', sku: 'TST-0004', lotId: 'l1').copyWith(
          variants: [
            ProductVariant(
              size: 'M',
              color: 'Negro',
              colorHex: '#1E1E1E',
              stock: 2,
              layers: [StockLayer(lotId: '', quantity: 2, receivedAt: stamp)],
            ),
          ],
        );

    bool match(Product product) {
      return matchesProductFilters(
        product: product,
        searchQuery: '',
        visibleCategories: const [ApparelCategory.remeras],
        visibleAudiences: const [],
        filters: const ProductFilters(onlyWithoutLot: true),
      );
    }

    expect(open.hasLot, isFalse);
    expect(assigned.hasLot, isTrue);
    expect(layered.hasLot, isTrue);
    expect(unassignedLayers.hasLot, isFalse);
    expect(match(open), isTrue);
    expect(match(assigned), isFalse);
    expect(match(layered), isFalse);
    expect(match(unassignedLayers), isTrue);

    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(open);
    await store.upsertProduct(assigned);
    store.applyFilters(const ProductFilters(onlyWithoutLot: true));
    expect(store.filteredProducts.map((product) => product.id), ['open']);
  });

  test('price sort uses the selling price', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    await store.upsertProduct(testProduct(id: 'list', price: 5000));
    await store.upsertProduct(
      testProduct(id: 'offer', sku: 'TST-0002', price: 20000, salePrice: 4000),
    );
    store.setSort(StockSort.priceAsc);
    expect(store.filteredProducts.map((product) => product.id), [
      'offer',
      'list',
    ]);
    store.setSort(StockSort.priceDesc);
    expect(store.filteredProducts.map((product) => product.id), [
      'list',
      'offer',
    ]);
  });
}
