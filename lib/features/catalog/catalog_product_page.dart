import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/catalog_guest_store.dart';
import '../../data/formatters.dart';
import '../../data/product_share.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/offer_price.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/product_equivalent_sizes.dart';
import '../../widgets/product_image.dart';
import '../../widgets/product_meta_chips.dart';
import '../../widgets/product_phone_gallery.dart';
import '../../widgets/qty_stepper.dart';
import '../../widgets/stock_dot.dart';
import '../../widgets/variant_picker.dart';
import '../product/product_share_button.dart';
import 'catalog_routes.dart';

class CatalogProductPage extends StatelessWidget {
  const CatalogProductPage({
    super.key,
    required this.id,
    this.shareProduct = shareProductLink,
  });

  final String id;
  final ProductLinkSharer shareProduct;

  @override
  Widget build(BuildContext context) {
    final store = catalogStoreOf(context);
    return ChangeNotifierProvider.value(
      value: store,
      child: _CatalogProductView(id: id, shareProduct: shareProduct),
    );
  }
}

class _CatalogProductView extends StatefulWidget {
  const _CatalogProductView({required this.id, required this.shareProduct});

  final String id;
  final ProductLinkSharer shareProduct;

  @override
  State<_CatalogProductView> createState() => _CatalogProductViewState();
}

class _CatalogProductViewState extends State<_CatalogProductView> {
  int _index = 0;
  VariantSelection _selection = const VariantSelection();
  final Map<String, int> _quantities = {};
  var _pieceQty = 1;
  String? _prefetchedId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prefetchGallery();
  }

  @override
  void didUpdateWidget(covariant _CatalogProductView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _prefetchedId = null;
      _prefetchGallery();
    }
  }

  void _prefetchGallery() {
    final product = context.read<CatalogGuestStore>().productById(widget.id);
    if (product == null || _prefetchedId == product.id) return;
    _prefetchedId = product.id;
    prefetchProductGallery(context, product);
  }

  VariantSelection _effective(Product product) {
    return VariantSelection.effective(product, _selection);
  }

  int _pieceQuantity(Product product) {
    final cap = product.pieceCount < 1 ? 1 : product.pieceCount;
    if (_pieceQty < 1) return 1;
    if (_pieceQty > cap) return cap;
    return _pieceQty;
  }

  void _add(CatalogGuestStore store, Product product) {
    if (product.byWeight) {
      final variant = product.pieceVariant;
      if (variant == null || variant.stock <= 0) return;
      store.addToCart(product, variant, quantity: _pieceQuantity(product));
      if (!mounted) return;
      setState(() => _pieceQty = 1);
      AppSnackBar.show(
        context,
        key: const ValueKey('catalog-added-snackbar'),
        content: Text('Agregamos ${product.name} al pedido.'),
      );
      return;
    }
    final variants = _effective(product).addableVariants(product);
    if (variants.isEmpty) return;
    for (final variant in variants) {
      store.addToCart(product, variant, quantity: _quantityFor(variant));
    }
    if (!mounted) return;
    AppSnackBar.show(
      context,
      key: const ValueKey('catalog-added-snackbar'),
      content: Text('Agregamos ${product.name} al pedido.'),
    );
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

  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogGuestStore>();
    final product = store.productById(widget.id);
    if (product == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => _back(context, store.companyId),
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
              const Expanded(
                child: Center(child: Text('No encontramos esta prenda.')),
              ),
            ],
          ),
        ),
      );
    }

    final selection = _effective(product);
    final images = product.images.isEmpty ? [''] : product.images;
    final variants = selection.addableVariants(product);
    final canAdd = product.byWeight
        ? product.pieceCount > 0
        : variants.isNotEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => _back(context, store.companyId),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Text(
                      store.company?.name ?? 'Catálogo',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ShareProductButton(
                    product: product,
                    companyId: store.companyId,
                    share: widget.shareProduct,
                  ),
                  IconButton(
                    tooltip: 'Pedido',
                    onPressed: () =>
                        context.push(catalogCartPath(store.companyId)),
                    icon: Badge(
                      isLabelVisible: store.cartCount > 0,
                      label: Text('${store.cartCount}'),
                      backgroundColor: AppColors.terracotta,
                      child: const Icon(Icons.shopping_bag_outlined),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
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
                      Row(
                        children: [
                          StockDot(
                            low: product.isLowStock || product.isOutOfStock,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            product.byWeight
                                ? weightGarmentStock(product)
                                : product.stock <= 0
                                ? 'Sin stock'
                                : 'Disponible',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: product.isLowStock
                                      ? AppColors.stockLow
                                      : AppColors.stockOk,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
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
                          _skuLabel(product, selection),
                          key: const ValueKey('catalog-product-sku'),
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
                  if (product.byWeight && product.sizeRange.trim().isNotEmpty)
                    _Attr('Talles', product.sizeRange.trim())
                  else if (!product.byWeight) ...[
                    VariantPicker(
                      product: product,
                      selection: selection,
                      onChanged: (s) => setState(() => _selection = s),
                      quantityFor: _quantityFor,
                      onQuantityChanged: _setQuantity,
                    ),
                    if (product.showsSizeSummary) ...[
                      const SizedBox(height: 12),
                      if (product.equivalentMatchesGarmentSize)
                        _Attr('Talle', product.sizeLabel)
                      else
                        ProductEquivalentSizes(product: product),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: product.byWeight && product.pieceCount <= 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (product.byWeight) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cantidad',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          QtyStepper(
                            key: const ValueKey('weight-piece-qty'),
                            value: _pieceQuantity(product),
                            max: product.pieceCount,
                            onChanged: (value) =>
                                setState(() => _pieceQty = value),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton.icon(
                      onPressed: canAdd ? () => _add(store, product) : null,
                      icon: const Icon(Icons.add_shopping_cart_outlined),
                      label: Text(
                        product.byWeight
                            ? 'Agregar al pedido'
                            : product.stock <= 0
                            ? 'Sin stock'
                            : 'Agregar al pedido',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  String _skuLabel(Product product, VariantSelection selection) {
    final variants = selection.addableVariants(product);
    final code = variants.length == 1
        ? product.variantSku(variants.first)
        : product.sku;
    return 'SKU: $code';
  }

  void _back(BuildContext context, String companyId) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(catalogPath(companyId));
    }
  }
}

class _Attr extends StatelessWidget {
  const _Attr(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
          ),
          const Spacer(),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
