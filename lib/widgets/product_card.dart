import 'package:flutter/material.dart';

import '../data/formatters.dart';
import '../models/product.dart';
import '../theme/tokens.dart';
import 'offer_price.dart';
import 'product_image.dart';
import 'size_chip_line.dart';
import 'stock_dot.dart';

class _WeightStock extends StatelessWidget {
  const _WeightStock({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final out = product.weightKg <= 0;
    final range = product.sizeRange.trim();
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: out
          ? AppColors.stockLow
          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72),
      fontWeight: out ? FontWeight.w700 : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StockDot(low: out),
            const SizedBox(width: 6),
            Text(weightGarmentStock(product), style: style),
          ],
        ),
        if (range.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            range,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ],
    );
  }
}

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.dense = false,
    this.filteredSizes = const {},
    this.showSizeChips = false,
  });

  final Product product;
  final VoidCallback onTap;
  final bool dense;
  final Set<String> filteredSizes;

  /// En inventario y catálogo, la fila bajo el código muestra talles.
  final bool showSizeChips;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);
    final missingLabel = product.missingSizeStockLabel(filteredSizes);
    final onlySize = product.onlySizeInStock;
    final sizeGap = missingLabel.isNotEmpty && !product.isOutOfStock;
    final out = product.isOutOfStock;
    final marked = sizeGap || out;

    return Material(
      color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: sizeGap
                  ? AppColors.stockGap
                  : out
                  ? AppColors.stockLow
                  : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
              width: marked ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ProductImage(
                        path: product.image,
                        fit: BoxFit.contain,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(AppRadii.md),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: marked
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: sizeGap
                                    ? AppColors.stockGap
                                    : AppColors.stockLow,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                sizeGap ? missingLabel : 'Sin stock',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: sizeGap
                                      ? AppColors.charcoal
                                      : Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.black.withValues(alpha: 0.55)
                                    : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.inventory_2_outlined,
                                    size: 12,
                                    color: product.isLowStock
                                        ? AppColors.stockLow
                                        : AppColors.stockOk,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    product.byWeight
                                        ? (product.pieceCount > 0
                                              ? '${product.pieceCount}'
                                              : product.weightKg <= 0
                                              ? '0 kg'
                                              : '${KiloFormat.of(product.weightKg)} kg')
                                        : '${product.stock}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(12, 10, 12, dense ? 10 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SKU: ${product.sku}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedText,
                      ),
                    ),
                    if (!dense &&
                        (product.categoryLabel.isNotEmpty ||
                            product.audienceLabel.isNotEmpty)) ...[
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (product.categoryLabel.isNotEmpty)
                            product.categoryLabel,
                          if (product.audienceLabel.isNotEmpty)
                            product.audienceLabel,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.slate,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (product.byWeight)
                      _WeightStock(product: product)
                    else if (showSizeChips)
                      SizeChipLine(sizes: product.sizes)
                    else if (onlySize != null)
                      StockLabel(stock: product.stock, size: onlySize)
                    else if (sizeGap)
                      Text(
                        missingLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.stockGap,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else
                      StockLabel(stock: product.stock),
                    const SizedBox(height: 6),
                    OfferPrice(
                      product: product,
                      labeled: true,
                      quote: true,
                      saleStyle: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.terracotta,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
