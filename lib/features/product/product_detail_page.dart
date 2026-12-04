import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/product_share.dart';
import '../../data/session_store.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/offer_price.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/product_equivalent_sizes.dart';
import '../../widgets/product_image.dart';
import '../../widgets/product_image_pager.dart';
import '../../widgets/product_meta_chips.dart';
import '../../widgets/product_phone_gallery.dart';
import '../../widgets/qty_stepper.dart';
import '../../widgets/stock_dot.dart';
import '../../widgets/variant_picker.dart';
import '../order/order_actions.dart';
import 'product_actions.dart';
import 'product_holders.dart';
import 'product_share_button.dart';
import 'restock_sheet.dart';

class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({
    super.key,
    required this.id,
    this.shareProduct = shareProductLink,
  });

  final String id;
  final ProductLinkSharer shareProduct;

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  int _index = 0;
  VariantSelection _selection = const VariantSelection();
  final Map<String, int> _quantities = {};
  var _pieceQty = 1;
  String? _prefetchedId;

  /// Tras agregar al pedido, no reponer la elección ni el talle único
  /// que sigue con stock hasta que la persona elija de nuevo.
  bool _selectionCleared = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prefetchGallery();
  }

  @override
  void didUpdateWidget(covariant ProductDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _prefetchedId = null;
      _selection = const VariantSelection();
      _quantities.clear();
      _selectionCleared = false;
      _prefetchGallery();
    }
  }

  void _prefetchGallery() {
    final product = context.read<AppStore>().productById(widget.id);
    if (product == null || _prefetchedId == product.id) return;
    _prefetchedId = product.id;
    prefetchProductGallery(context, product);
  }

  VariantSelection _effective(Product product) {
    if (_selectionCleared) return const VariantSelection();
    return VariantSelection.effective(product, _selection);
  }

  void _onSelection(VariantSelection selection) {
    setState(() {
      _selectionCleared = false;
      _selection = selection;
    });
  }

  String _quantityKey(ProductVariant variant) =>
      '${variant.color}|${variant.size}';

  int _quantityFor(ProductVariant variant) {
    final stored = _quantities[_quantityKey(variant)] ?? 1;
    final cap = variant.stock < 1 ? 1 : variant.stock;
    if (stored < 1) return 1;
    if (stored > cap) return cap;
    return stored;
  }

  void _setQuantity(ProductVariant variant, int quantity) {
    setState(() => _quantities[_quantityKey(variant)] = quantity);
  }

  int _pieceQuantity(Product product) {
    final cap = product.pieceCount < 1 ? 1 : product.pieceCount;
    if (_pieceQty < 1) return 1;
    if (_pieceQty > cap) return cap;
    return _pieceQty;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final product = store.productById(widget.id);
    if (product == null) {
      return const Center(child: Text('No encontramos esta prenda.'));
    }
    final selection = _effective(product);

    final images = product.images.isEmpty ? [''] : product.images;
    final variants = selection.addableVariants(product);
    final canAdd = product.byWeight
        ? product.pieceCount > 0
        : variants.isNotEmpty;
    final variant = variants.length == 1 ? variants.first : null;
    final wide = AppBreakpoints.isWide(context);
    final canDelete = canDeleteProduct(context);
    final canSeeLot = context.watch<SessionStore?>()?.canManageLots ?? false;
    final lotLines = <String>[
      if (canSeeLot && product.byWeight && product.lotId.trim().isNotEmpty)
        if (store.lotById(product.lotId) case final lot?)
          '${lot.displayName} · ${KiloFormat.of(product.weightKg)} kg',
      if (canSeeLot && !product.byWeight)
        for (final holding in product.lotHoldings)
          if (store.lotById(holding.lotId) case final lot?)
            '${lot.displayName} · ${holding.quantity}',
    ];
    final lotSection = canSeeLot
        ? _LotSection(
            lines: lotLines,
            onRestock: () => showRestockSheet(context, product.id),
          )
        : null;

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/');
                      }
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Text(
                      'Detalle',
                      textAlign: TextAlign.start,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('product-holders'),
                    tooltip: 'Quién se la llevó',
                    onPressed: () =>
                        showProductHoldersSheet(context, product.id),
                    icon: const Icon(Icons.history),
                  ),
                  ShareProductButton(
                    product: product,
                    share: widget.shareProduct,
                  ),
                  if (!wide) ...[
                    IconButton(
                      tooltip: 'Editar',
                      onPressed: () =>
                          context.go('/producto/${product.id}/editar'),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    if (canDelete)
                      DeleteProductButton(product: product, iconOnly: true),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (wide)
                    _WideDetail(
                      product: product,
                      images: images,
                      index: _index,
                      onIndex: (i) => setState(() => _index = i),
                      selection: selection,
                      onSelection: _onSelection,
                      quantityFor: _quantityFor,
                      onQuantityChanged: _setQuantity,
                      pieceQty: _pieceQuantity(product),
                      onPieceQty: (value) => setState(() => _pieceQty = value),
                      canAdd: canAdd,
                      variant: variant,
                      onAdd: () => _add(store, product),
                      onEdit: () =>
                          context.go('/producto/${product.id}/editar'),
                      onDelete: canDelete
                          ? () => deleteProductWithConfirm(
                              context: context,
                              product: product,
                            )
                          : null,
                      lotSection: lotSection,
                    )
                  else ...[
                    ProductPhoneGallery(
                      images: images,
                      index: _index,
                      onIndex: (i) => setState(() => _index = i),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            product.name,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        _TotalStock(product: product),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        OfferPrice(
                          product: product,
                          quote: true,
                          saleStyle: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.terracotta,
                                fontWeight: product.onSale
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                              ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'SKU: ${product.sku}',
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.mutedText),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ProductMetaChips(product: product),
                    ?lotSection,
                    if (product.byWeight)
                      _WeightDetail(product: product)
                    else ...[
                      VariantPicker(
                        product: product,
                        selection: selection,
                        onChanged: _onSelection,
                        quantityFor: _quantityFor,
                        onQuantityChanged: _setQuantity,
                      ),
                      if (product.showsSizeSummary) ...[
                        const SizedBox(height: 12),
                        ..._productSizeAttrs(product),
                      ],
                    ],
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
            if (!wide && (!product.byWeight || product.pieceCount > 0))
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (product.byWeight)
                        _PieceQtyRow(
                          quantity: _pieceQuantity(product),
                          max: product.pieceCount,
                          onChanged: (value) =>
                              setState(() => _pieceQty = value),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: canAdd ? () => _add(store, product) : null,
                          icon: const Icon(
                            Icons.shopping_bag_outlined,
                            size: 18,
                          ),
                          label: const Text('Agregar al pedido'),
                        ),
                      ),
                      if (!canAdd && !product.byWeight && product.stock <= 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'No hay stock disponible.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.mutedText),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(AppStore store, Product product) async {
    if (product.byWeight) {
      final variant = product.pieceVariant;
      if (variant == null || variant.stock <= 0) return;
      final order = await showOrderTargetSheet(context);
      if (order == null || !mounted) return;
      final quantity = _pieceQuantity(product);
      final added = store.addToOrder(
        product,
        variant,
        quantity: quantity,
        orderId: order.id,
      );
      if (!added || !mounted) return;
      setState(() => _pieceQty = 1);
      AppSnackBar.show(
        context,
        content: Text(
          'Agregada a ${order.customer.name}: ${product.name} · $quantity',
        ),
      );
      context.push('/pedido/${order.id}');
      return;
    }
    final variants = _effective(product).addableVariants(product);
    if (variants.isEmpty) return;
    final order = await showOrderTargetSheet(context);
    if (order == null || !mounted) return;
    final added = <ProductVariant>[];
    for (final variant in variants) {
      if (store.addToOrder(
        product,
        variant,
        quantity: _quantityFor(variant),
        orderId: order.id,
      )) {
        added.add(variant);
      }
    }
    if (added.isEmpty || !mounted) return;
    setState(() {
      _selection = const VariantSelection();
      _quantities.clear();
      _selectionCleared = true;
    });
    final detail = [
      for (final variant in added) '${variant.size} ${variant.color}',
    ].join(', ');
    AppSnackBar.show(
      context,
      content: Text(
        'Agregada a ${order.customer.name}: ${product.name} · $detail',
      ),
    );
    context.push('/pedido/${order.id}');
  }
}

class _WideDetail extends StatelessWidget {
  const _WideDetail({
    required this.product,
    required this.images,
    required this.index,
    required this.onIndex,
    required this.selection,
    required this.onSelection,
    required this.quantityFor,
    required this.onQuantityChanged,
    required this.pieceQty,
    required this.onPieceQty,
    required this.canAdd,
    required this.variant,
    required this.onAdd,
    required this.onEdit,
    this.onDelete,
    this.lotSection,
  });

  final Product product;
  final List<String> images;
  final int index;
  final ValueChanged<int> onIndex;
  final VariantSelection selection;
  final ValueChanged<VariantSelection> onSelection;
  final int Function(ProductVariant variant) quantityFor;
  final void Function(ProductVariant variant, int quantity) onQuantityChanged;
  final int pieceQty;
  final ValueChanged<int> onPieceQty;
  final bool canAdd;
  final ProductVariant? variant;
  final VoidCallback onAdd;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final Widget? lotSection;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              ProductImagePager(
                images: images,
                index: index,
                onIndex: onIndex,
                aspectRatio: 1,
              ),
              if (images.length > 1) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: images.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final selected = i == index;
                      return InkWell(
                        key: ValueKey('product-gallery-thumb-$i'),
                        onTap: () => onIndex(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppColors.terracotta
                                  : AppColors.lightBorder,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: ProductImage(
                            path: images[i],
                            fit: BoxFit.contain,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 32),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.mutedText,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                product.name,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _TotalStock(product: product),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  OfferPrice(
                    product: product,
                    quote: true,
                    saleStyle: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(
                          color: AppColors.terracotta,
                          fontWeight: product.onSale
                              ? FontWeight.w800
                              : FontWeight.w700,
                        ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'SKU: ${variant == null ? product.sku : product.variantSku(variant!)}',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedText,
                      ),
                    ),
                  ),
                ],
              ),
              if (lotSection != null) ...[
                const SizedBox(height: 8),
                lotSection!,
              ],
              const SizedBox(height: 16),
              if (product.byWeight) ...[
                _WeightDetail(product: product),
                if (product.pieceCount > 0) ...[
                  const SizedBox(height: 12),
                  _PieceQtyRow(
                    quantity: pieceQty,
                    max: product.pieceCount,
                    onChanged: onPieceQty,
                  ),
                ],
              ] else ...[
                if (product.showsSizeSummary) ...[
                  ..._productSizeAttrs(product),
                  const SizedBox(height: 12),
                ],
                VariantPicker(
                  product: product,
                  selection: selection,
                  onChanged: onSelection,
                  quantityFor: quantityFor,
                  onQuantityChanged: onQuantityChanged,
                ),
              ],
              const SizedBox(height: 12),
              if (!product.byWeight || product.pieceCount > 0)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: canAdd ? onAdd : null,
                    icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                    label: const Text('Agregar al pedido'),
                  ),
                ),
              TextButton(onPressed: onEdit, child: const Text('Editar prenda')),
              if (onDelete != null)
                TextButton.icon(
                  key: const ValueKey('delete-product'),
                  onPressed: onDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.stockLow,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar prenda'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LotSection extends StatelessWidget {
  const _LotSection({required this.lines, required this.onRestock});

  final List<String> lines;
  final VoidCallback onRestock;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          _Attr('Lote', line, Icons.inventory_2_outlined),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('restock-product'),
            onPressed: onRestock,
            icon: const Icon(Icons.add_box_outlined, size: 18),
            label: const Text('Reponer stock'),
          ),
        ),
      ],
    );
  }
}

class _PieceQtyRow extends StatelessWidget {
  const _PieceQtyRow({
    required this.quantity,
    required this.max,
    required this.onChanged,
  });

  final int quantity;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Cantidad',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          QtyStepper(
            key: const ValueKey('weight-piece-qty'),
            value: quantity,
            max: max < 1 ? 1 : max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _WeightDetail extends StatelessWidget {
  const _WeightDetail({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final range = product.sizeRange.trim();
    if (range.isEmpty) return const SizedBox.shrink();
    return _Attr('Talles', range, Icons.straighten);
  }
}

class _TotalStock extends StatelessWidget {
  const _TotalStock({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final out = product.isOutOfStock;
    final low = !out && product.isLowStock;
    final color = out || low ? AppColors.stockLow : AppColors.stockOk;
    final label = product.byWeight
        ? weightGarmentStock(product)
        : (out ? 'Sin stock' : '${product.stock} en stock');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StockDot(low: out || low),
        const SizedBox(width: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

List<Widget> _productSizeAttrs(Product product) {
  if (product.equivalentMatchesGarmentSize) {
    return [_Attr('Talle', product.sizeLabel, Icons.straighten)];
  }
  return [ProductEquivalentSizes(product: product)];
}

class _Attr extends StatelessWidget {
  const _Attr(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.mutedText),
          const SizedBox(width: 10),
          SizedBox(
            width: 128,
            child: Text(
              label.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.mutedText,
                letterSpacing: 0.4,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
