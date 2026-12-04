import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../models/lot.dart';
import '../../models/lot_stats.dart';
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

Future<void> showLotShareSheet(
  BuildContext context, {
  required Lot lot,
  String? size,
  String? category,
  bool countReservedAsSold = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _LotShareSheet(
        lotId: lot.id,
        size: size,
        category: category,
        countReservedAsSold: countReservedAsSold,
        onOpen: (productId) {
          Navigator.pop(sheetContext);
          context.push('/producto/$productId');
        },
      );
    },
  );
}

String lotShareTitle({String? size, String? category}) {
  if (category != null) return category;
  final label = size ?? '';
  final normalized = label.toLowerCase();
  if (normalized == 'sin talle' || normalized.startsWith('talle')) {
    return label;
  }
  return 'Talle $label';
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
                      final subtitle =
                          product.byWeight && product.lotId.trim() == lotId
                          ? '${weightGarmentStock(product)} en este lote'
                          : units == 0
                          ? 'Sin stock en este lote'
                          : units == 1
                          ? '1 en este lote'
                          : '$units en este lote';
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
                        subtitle: Text(subtitle),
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

class _LotShareSheet extends StatelessWidget {
  const _LotShareSheet({
    required this.lotId,
    required this.onOpen,
    this.size,
    this.category,
    this.countReservedAsSold = false,
  });

  final String lotId;
  final String? size;
  final String? category;
  final bool countReservedAsSold;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final lot = store.lotById(lotId);
    final garments = lot == null
        ? const <LotGarmentShare>[]
        : garmentsForLotShare(
            lot: lot,
            products: store.products,
            openOrders: store.orders,
            closedOrders: store.closedOrders,
            size: size,
            category: category,
            countReservedAsSold: countReservedAsSold,
          );
    final title = lotShareTitle(size: size, category: category);
    final empty = category != null
        ? 'No hay prendas de esta categoría.'
        : 'No hay prendas de este talle.';
    return SizedBox(
      key: const ValueKey('lot-share-sheet'),
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(title),
            subtitle: Text(lot?.displayName ?? 'Lote'),
          ),
          Expanded(
            child: garments.isEmpty
                ? Center(
                    child: Text(
                      empty,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
                    ),
                  )
                : ListView.separated(
                    itemCount: garments.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final garment = garments[index];
                      final product = garment.product;
                      return ListTile(
                        key: ValueKey('lot-share-${product.id}'),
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
                        subtitle: Text(garment.detail),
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
