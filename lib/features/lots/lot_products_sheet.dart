import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../models/lot.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/product_image.dart';

Future<void> showLotProductsSheet(BuildContext context, Lot lot) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _LotProductsSheet(
        lotId: lot.id,
        onOpen: (productId) {
          Navigator.pop(sheetContext);
          context.push('/producto/$productId');
        },
      );
    },
  );
}

class _LotProductsSheet extends StatelessWidget {
  const _LotProductsSheet({required this.lotId, required this.onOpen});

  final String lotId;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final lot = store.lotById(lotId);
    final products = productsInLot(store.products, lotId);
    return SizedBox(
      key: const ValueKey('lot-products-sheet'),
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: const Text('Prendas del lote'),
            subtitle: Text(lot?.displayName ?? 'Lote'),
          ),
          Expanded(
            child: products.isEmpty
                ? Center(
                    child: Text(
                      'Este lote no tiene prendas.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
                    ),
                  )
                : ListView.separated(
                    itemCount: products.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final units = product.unitsInLot(lotId);
                      return ListTile(
                        key: ValueKey('lot-product-${product.id}'),
                        leading: SizedBox(
                          width: 48,
                          height: 48,
                          child: ProductImage(
                            path: product.images.isEmpty
                                ? ''
                                : product.images.first,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        title: Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          units == 0
                              ? 'Sin stock en este lote'
                              : units == 1
                              ? '1 en este lote'
                              : '$units en este lote',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => onOpen(product.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

List<Product> productsInLot(List<Product> products, String lotId) {
  final id = lotId.trim();
  if (id.isEmpty) return const [];
  final matching = [
    for (final product in products)
      if (!product.isDeleted &&
          (product.unitsInLot(id) > 0 || product.lotId.trim() == id))
        product,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return matching;
}
