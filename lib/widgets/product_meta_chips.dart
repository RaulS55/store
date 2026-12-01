import 'package:flutter/material.dart';

import '../models/product.dart';
import '../theme/tokens.dart';

/// Categoría, público y marca en una fila compacta. Si no entran, bajan.
class ProductMetaChips extends StatelessWidget {
  const ProductMetaChips({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final items = <_Meta>[
      if (product.categoryLabel.isNotEmpty)
        _Meta(
          icon: Icons.category_outlined,
          value: product.categoryLabel,
          kind: 'Categoría',
        ),
      if (product.audienceLabel.isNotEmpty)
        _Meta(
          icon: Icons.person_outline,
          value: product.audienceLabel,
          kind: 'Público',
        ),
      if (product.brand.trim().isNotEmpty)
        _Meta(
          icon: Icons.storefront_outlined,
          value: product.brand.trim(),
          kind: 'Marca',
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items)
                _MetaChip(item: item, maxWidth: constraints.maxWidth),
            ],
          );
        },
      ),
    );
  }
}

class _Meta {
  const _Meta({required this.icon, required this.value, required this.kind});

  final IconData icon;
  final String value;
  final String kind;
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.item, required this.maxWidth});

  final _Meta item;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMax = (maxWidth - 40).clamp(0.0, maxWidth);
    return Semantics(
      label: '${item.kind}: ${item.value}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.icon, size: 14, color: AppColors.mutedText),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: textMax),
              child: Text(
                item.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
