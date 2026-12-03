import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/offer_price.dart';
import '../../widgets/product_image.dart';
import '../../widgets/product_image_viewer.dart';
import '../../widgets/stock_dot.dart';

class ProductTable extends StatelessWidget {
  const ProductTable({
    super.key,
    required this.products,
    this.filteredSizes = const {},
  });

  final List<Product> products;
  final Set<String> filteredSizes;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ivaEnabled = context.watch<AppStore>().ivaEnabled;
    final headerStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: AppColors.mutedText,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.3,
    );

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.sizeOf(context).width - 280,
          ),
          child: DataTable(
            showCheckboxColumn: false,
            headingRowHeight: 48,
            dataRowMinHeight: 68,
            dataRowMaxHeight: 96,
            headingTextStyle: headerStyle,
            columns: const [
              DataColumn(label: Text('PRODUCTO')),
              DataColumn(label: Text('CATEGORÍA')),
              DataColumn(label: Text('PÚBLICO')),
              DataColumn(label: Text('TALLE EN PRENDA')),
              DataColumn(label: Text('TALLE EQUIV.')),
              DataColumn(label: Text('COLOR')),
              DataColumn(label: Text('MARCA')),
              DataColumn(label: Text('STOCK')),
              DataColumn(label: Text('PRECIO')),
              DataColumn(label: Text('ESTADO')),
            ],
            rows: [
              for (final product in products)
                for (final missingLabel in [
                  product.missingSizeStockLabel(filteredSizes),
                ])
                  DataRow(
                    color: product.isOutOfStock
                        ? const WidgetStatePropertyAll(Color(0x14E03131))
                        : missingLabel.isNotEmpty
                        ? const WidgetStatePropertyAll(Color(0x1FE6A817))
                        : null,
                    onSelectChanged: (_) =>
                        context.push('/producto/${product.id}'),
                    cells: [
                      DataCell(
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => showProductImageViewer(
                                context: context,
                                images: productImageEntries(product.images),
                              ),
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: ProductImage(
                                  path: product.image,
                                  fit: BoxFit.cover,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'SKU: ${product.sku}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.mutedText),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      DataCell(
                        Text(
                          product.categoryLabel.isEmpty
                              ? '—'
                              : product.categoryLabel,
                        ),
                      ),
                      DataCell(
                        Text(
                          product.audienceLabel.isEmpty
                              ? '—'
                              : product.audienceLabel,
                        ),
                      ),
                      DataCell(
                        Text(
                          product.byWeight
                              ? (product.sizeRange.trim().isEmpty
                                    ? '—'
                                    : product.sizeRange.trim())
                              : product.sizeLabel,
                        ),
                      ),
                      DataCell(
                        Text(
                          product.byWeight ? '—' : product.equivalentSizeLabel,
                        ),
                      ),
                      DataCell(
                        product.byWeight
                            ? const Text('—')
                            : Row(
                                children: [
                                  for (final color in product.colors.take(4))
                                    if (!color.isCustom)
                                      Container(
                                        width: 10,
                                        height: 10,
                                        margin: const EdgeInsets.only(right: 4),
                                        decoration: BoxDecoration(
                                          color: color.color,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppColors.lightBorder,
                                          ),
                                        ),
                                      ),
                                  const SizedBox(width: 4),
                                  Text(product.colorLabel),
                                ],
                              ),
                      ),
                      DataCell(
                        Text(
                          product.brand.trim().isEmpty ? '—' : product.brand,
                        ),
                      ),
                      DataCell(
                        _StockColumnText(
                          product: product,
                          missingLabel: missingLabel,
                        ),
                      ),
                      DataCell(
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OfferPrice(
                              product: product,
                              quote: true,
                              saleStyle: TextStyle(
                                fontWeight: product.onSale
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: product.onSale
                                    ? AppColors.terracotta
                                    : null,
                              ),
                            ),
                            if (ivaEnabled)
                              Text(
                                '+ IVA',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: AppColors.mutedText),
                              ),
                          ],
                        ),
                      ),
                      DataCell(
                        Row(
                          children: [
                            StockDot(
                              low: product.isOutOfStock || product.isLowStock,
                              color:
                                  missingLabel.isNotEmpty &&
                                      !product.isOutOfStock
                                  ? AppColors.stockGap
                                  : null,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              missingLabel.isNotEmpty && !product.isOutOfStock
                                  ? missingLabel
                                  : product.isOutOfStock
                                  ? 'Sin stock'
                                  : product.isLowStock
                                  ? 'Bajo stock'
                                  : 'Disponible',
                              style: TextStyle(
                                color:
                                    missingLabel.isNotEmpty &&
                                        !product.isOutOfStock
                                    ? AppColors.stockGap
                                    : product.isOutOfStock
                                    ? AppColors.stockLow
                                    : null,
                                fontWeight:
                                    product.isOutOfStock ||
                                        (missingLabel.isNotEmpty &&
                                            !product.isOutOfStock)
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StockColumnText extends StatelessWidget {
  const _StockColumnText({required this.product, required this.missingLabel});

  final Product product;
  final String missingLabel;

  @override
  Widget build(BuildContext context) {
    final onlySize = product.onlySizeInStock;
    final gap =
        onlySize == null && missingLabel.isNotEmpty && !product.isOutOfStock;
    final style = TextStyle(
      color: gap
          ? AppColors.stockGap
          : product.isOutOfStock || product.isLowStock
          ? AppColors.stockLow
          : null,
      fontWeight: FontWeight.w600,
    );
    if (product.byWeight) {
      return Text(
        product.weightKg <= 0
            ? 'Sin stock'
            : '${KiloFormat.of(product.weightKg)} kg',
        style: style,
      );
    }
    if (product.isOutOfStock) {
      return Text('Sin stock', style: style);
    }
    if (onlySize != null) {
      return Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(
              text: onlySize,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: ' · ${product.stock}'),
          ],
        ),
      );
    }
    if (missingLabel.isNotEmpty) {
      return Text(missingLabel, style: style);
    }
    return Text('Stock: ${product.stock}', style: style);
  }
}
