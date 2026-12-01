import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/theme/app_theme.dart';
import 'package:store_app/widgets/variant_picker.dart';

Product _garment() {
  final stamp = DateTime.utc(2026, 9, 11);
  return Product(
    id: 'p-multi',
    name: 'Remera',
    sku: 'RM-1',
    category: ApparelCategory.remeras,
    brand: 'Test',
    price: 10000,
    images: const [],
    variants: const [
      ProductVariant(size: 'L', color: 'Negro', colorHex: '#1E1E1E', stock: 4),
      ProductVariant(size: 'S', color: 'Negro', colorHex: '#1E1E1E', stock: 6),
      ProductVariant(size: 'M', color: 'Negro', colorHex: '#1E1E1E', stock: 3),
      ProductVariant(size: 'M', color: 'Rojo', colorHex: '#C62828', stock: 2),
    ],
    createdAt: stamp,
    updatedAt: stamp,
  );
}

Finder _sizeChip(String color, String size) {
  return find.byKey(ValueKey('variant-size-$color-$size'));
}

void main() {
  test('effective selection keeps stocked sizes of every chosen color', () {
    final product = _garment();
    final next = VariantSelection.effective(
      product,
      const VariantSelection(
        picks: {
          'Rojo': {'L', 'M'},
          'Negro': {'S', 'XL'},
        },
      ),
    );
    expect(next.sizesOf('Rojo'), {'M'});
    expect(next.sizesOf('Negro'), {'S'});
    expect(product.sizesForColor('Rojo'), ['M']);
    expect(product.sizesForColor('Negro'), ['S', 'M', 'L']);
  });

  testWidgets('sizes sit under each color and several can be selected', (
    tester,
  ) async {
    final product = _garment();
    var selection = const VariantSelection();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return VariantPicker(
                product: product,
                selection: selection,
                onChanged: (next) => setState(() => selection = next),
              );
            },
          ),
        ),
      ),
    );

    expect(
      tester.getTopLeft(find.byKey(const ValueKey('variant-color-Negro'))).dy,
      lessThan(tester.getTopLeft(_sizeChip('Negro', 'S')).dy),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('variant-color-Negro'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('variant-color-Rojo'))).dy,
      ),
    );
    expect(
      find.descendant(of: _sizeChip('Negro', 'L'), matching: find.text('4u')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _sizeChip('Rojo', 'M'), matching: find.text('2u')),
      findsOneWidget,
    );
    expect(_sizeChip('Negro', 'L'), findsOneWidget);
    expect(_sizeChip('Rojo', 'L'), findsNothing);
    expect(_sizeChip('Rojo', 'M'), findsOneWidget);
    expect(
      tester.getTopLeft(_sizeChip('Negro', 'S')).dx,
      lessThan(tester.getTopLeft(_sizeChip('Negro', 'M')).dx),
    );
    expect(
      tester.getTopLeft(_sizeChip('Negro', 'M')).dx,
      lessThan(tester.getTopLeft(_sizeChip('Negro', 'L')).dx),
    );
    expect(find.text('Sin selección'), findsOneWidget);
    expect(find.text('Toca un talle arriba'), findsOneWidget);
    expect(find.text('Elegí uno o más talles'), findsNothing);

    await tester.tap(_sizeChip('Negro', 'L'));
    await tester.pump();
    await tester.tap(_sizeChip('Negro', 'S'));
    await tester.pump();

    expect(selection.sizesOf('Negro'), {'S', 'L'});
    expect(selection.sizesOf('Rojo'), isEmpty);
    expect(
      [for (final variant in selection.addableVariants(product)) variant.size],
      ['S', 'L'],
    );
    expect(find.text('S Negro'), findsOneWidget);
    expect(find.text('L Negro'), findsOneWidget);
    expect(find.text('S, L Negro'), findsNothing);
  });

  testWidgets('sizes of different colors stay selected together', (
    tester,
  ) async {
    final product = _garment();
    var selection = const VariantSelection();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return VariantPicker(
                product: product,
                selection: selection,
                onChanged: (next) => setState(() => selection = next),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(_sizeChip('Negro', 'L'));
    await tester.pump();
    await tester.tap(_sizeChip('Rojo', 'M'));
    await tester.pump();

    expect(selection.sizesOf('Negro'), {'L'});
    expect(selection.sizesOf('Rojo'), {'M'});
    expect(
      [
        for (final variant in selection.addableVariants(product))
          '${variant.color} ${variant.size}',
      ],
      ['Negro L', 'Rojo M'],
    );
    expect(find.text('L Negro'), findsOneWidget);
    expect(find.text('M Rojo'), findsOneWidget);
    expect(find.text('L Negro · M Rojo'), findsNothing);
  });

  testWidgets('sheet can add several sizes of the same color', (tester) async {
    final product = _garment();
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              host = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final future = showVariantPickerSheet(host, product);
    await tester.pumpAndSettle();

    await tester.tap(_sizeChip('Negro', 'S'));
    await tester.pump();
    await tester.tap(_sizeChip('Negro', 'M'));
    await tester.pump();
    await tester.tap(find.text('Agregar 2 al pedido'));
    await tester.pumpAndSettle();

    final variants = await future;
    expect(variants, isNotNull);
    expect([for (final variant in variants!) variant.size], ['S', 'M']);
    expect(variants.every((variant) => variant.color == 'Negro'), isTrue);
  });

  testWidgets('sheet can add sizes from different colors', (tester) async {
    final product = _garment();
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              host = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final future = showVariantPickerSheet(host, product);
    await tester.pumpAndSettle();

    await tester.tap(_sizeChip('Negro', 'S'));
    await tester.pump();
    await tester.tap(_sizeChip('Rojo', 'M'));
    await tester.pump();
    await tester.tap(find.text('Agregar 2 al pedido'));
    await tester.pumpAndSettle();

    final variants = await future;
    expect(
      [for (final variant in variants!) '${variant.color} ${variant.size}'],
      ['Negro S', 'Rojo M'],
    );
  });

  testWidgets('a size of another color does not mark this color as out', (
    tester,
  ) async {
    final product = _garment();
    var selection = const VariantSelection();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return VariantPicker(
                product: product,
                selection: selection,
                onChanged: (next) => setState(() => selection = next),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('sin stock'), findsNothing);
    expect(find.textContaining('·  0'), findsNothing);

    await tester.tap(_sizeChip('Negro', 'L'));
    await tester.pump();

    expect(find.text('sin stock'), findsNothing);
    expect(find.text('2 u.'), findsOneWidget);

    await tester.tap(find.text('Rojo'));
    await tester.pump();

    expect(selection.sizesOf('Negro'), {'L'});
    expect(selection.sizesOf('Rojo'), {'M'});
    expect(_sizeChip('Rojo', 'L'), findsNothing);
    expect(_sizeChip('Negro', 'L'), findsOneWidget);
    expect(_sizeChip('Rojo', 'M'), findsOneWidget);
    expect(find.text('sin stock'), findsNothing);
    expect(find.text('2 u.'), findsOneWidget);
  });

  testWidgets('an empty size does not show a zero beside it', (tester) async {
    final stamp = DateTime.utc(2026, 9, 11);
    final product = Product(
      id: 'p-empty',
      name: 'Remera',
      sku: 'RM-0',
      category: ApparelCategory.remeras,
      brand: 'Test',
      price: 10000,
      images: const [],
      variants: const [
        ProductVariant(size: 'L', color: 'Rosa', colorHex: '#E091A8', stock: 0),
        ProductVariant(
          size: 'M',
          color: 'Rosa',
          colorHex: '#E091A8',
          stock: 12,
        ),
      ],
      createdAt: stamp,
      updatedAt: stamp,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: VariantPicker(
            product: product,
            selection: const VariantSelection(),
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(
      find.descendant(of: _sizeChip('Rosa', 'L'), matching: find.text('0')),
      findsNothing,
    );
    expect(
      find.descendant(of: _sizeChip('Rosa', 'M'), matching: find.text('+9u')),
      findsOneWidget,
    );
  });

  testWidgets('each chosen size gets its own quantity stepper', (tester) async {
    final product = _garment();
    var selection = const VariantSelection();
    final quantities = <String, int>{};
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return VariantPicker(
                product: product,
                selection: selection,
                onChanged: (next) => setState(() => selection = next),
                quantityFor: (variant) =>
                    quantities['${variant.color}|${variant.size}'] ?? 1,
                onQuantityChanged: (variant, quantity) => setState(
                  () =>
                      quantities['${variant.color}|${variant.size}'] = quantity,
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsNothing);

    await tester.tap(_sizeChip('Negro', 'L'));
    await tester.pump();
    await tester.tap(_sizeChip('Negro', 'S'));
    await tester.pump();

    expect(find.text('S Negro'), findsOneWidget);
    expect(find.text('L Negro'), findsOneWidget);
    expect(find.text('Cantidad'), findsNWidgets(2));
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsNWidgets(2));

    final addButtons = find.byIcon(Icons.add);
    await tester.tap(addButtons.at(1));
    await tester.pump();
    expect(quantities['Negro|L'], 2);
    expect(quantities['Negro|S'], isNull);
  });
}
