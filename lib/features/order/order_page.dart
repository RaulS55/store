import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/invoice_pdf.dart';
import '../../data/money.dart';
import '../../models/company.dart';
import '../../models/order.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_confirm_dialog.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/offer_price.dart';
import '../../widgets/product_image.dart';
import '../../widgets/qty_stepper.dart';
import '../../widgets/search_field.dart';
import '../../widgets/variant_picker.dart';
import 'order_actions.dart';
import 'order_calculation.dart';

class OrderPage extends StatefulWidget {
  const OrderPage({
    super.key,
    required this.orderId,
    this.shareInvoice = shareInvoicePdf,
  });

  final String orderId;
  final InvoiceSharer shareInvoice;

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final order = context.read<AppStore>().orderById(widget.orderId);
      if (order != null && order.isActive) {
        context.read<AppStore>().setActiveOrder(widget.orderId);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final order = store.orderById(widget.orderId);
    if (order == null) {
      return SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No encontramos este pedido.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.go('/pedido'),
                child: const Text('Volver a pedidos'),
              ),
            ],
          ),
        ),
      );
    }
    final wide = AppBreakpoints.isWide(context);
    return wide
        ? _WebOrder(
            order: order,
            query: _query,
            onQuery: _setQuery,
            onAdded: _clearSearch,
            search: _search,
            shareInvoice: widget.shareInvoice,
          )
        : _MobileOrder(
            order: order,
            query: _query,
            onQuery: _setQuery,
            onAdded: _clearSearch,
            search: _search,
            shareInvoice: widget.shareInvoice,
          );
  }

  void _setQuery(String value) => setState(() => _query = value);

  void _clearSearch() {
    if (!mounted) return;
    _search.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _query = '');
  }
}

void _leaveOrder(BuildContext context, DraftOrder order) {
  if (context.canPop()) {
    context.pop();
    return;
  }
  if (order.isClosed) {
    context.go('/clientes/${order.customer.id}');
    return;
  }
  context.go('/pedido');
}

class _OrderHeader extends StatelessWidget {
  const _OrderHeader({
    required this.order,
    this.wide = false,
    this.shareInvoice = shareInvoicePdf,
  });

  final DraftOrder order;
  final bool wide;
  final InvoiceSharer shareInvoice;

  @override
  Widget build(BuildContext context) {
    final titleStyle = wide
        ? Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)
        : Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    final showTitle = wide || order.isClosed;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('leave-order'),
          onPressed: () => _leaveOrder(context, order),
          icon: const Icon(Icons.arrow_back),
        ),
        if (wide) const SizedBox(width: 4),
        Expanded(
          child: Row(
            children: [
              if (showTitle)
                Flexible(
                  child: Text(
                    order.isClosed ? 'Pedido cerrado' : 'Armar pedido',
                    textAlign: TextAlign.start,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 8),
              Flexible(child: _StatusBadge(order: order)),
            ],
          ),
        ),
        CustomerWhatsAppButton(phone: order.customer.phone),
        if (!order.isClosed) OrderSenaButton(order: order),
        ShareOrderButton(order: order, shareInvoice: shareInvoice),
        if (!order.isClosed) CancelOrderButton(order: order),
      ],
    );
  }
}

class _MobileOrder extends StatelessWidget {
  const _MobileOrder({
    required this.order,
    required this.query,
    required this.onQuery,
    required this.onAdded,
    required this.search,
    required this.shareInvoice,
  });

  final DraftOrder order;
  final String query;
  final ValueChanged<String> onQuery;
  final VoidCallback onAdded;
  final TextEditingController search;
  final InvoiceSharer shareInvoice;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: _OrderHeader(order: order, shareInvoice: shareInvoice),
          ),
          if (!order.isClosed) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SearchField(
                controller: search,
                hint: 'Buscar productos para agregar...',
                onChanged: onQuery,
              ),
            ),
            if (query.isNotEmpty)
              _SearchHits(query: query, orderId: order.id, onAdded: onAdded),
          ],
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                _CustomerTile(order: order, readOnly: order.isClosed),
                const SizedBox(height: 10),
                if (order.lines.isEmpty)
                  const _EmptyLines()
                else
                  for (final line in order.sortedLines)
                    _LineTile(
                      orderId: order.id,
                      line: line,
                      readOnly: order.isClosed,
                    ),
                const SizedBox(height: 12),
                OrderCalculationCard(order: order),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _OrderActions(order: order),
          ),
        ],
      ),
    );
  }
}

class _WebOrder extends StatelessWidget {
  const _WebOrder({
    required this.order,
    required this.query,
    required this.onQuery,
    required this.onAdded,
    required this.search,
    required this.shareInvoice,
  });

  final DraftOrder order;
  final String query;
  final ValueChanged<String> onQuery;
  final VoidCallback onAdded;
  final TextEditingController search;
  final InvoiceSharer shareInvoice;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _OrderHeader(order: order, wide: true, shareInvoice: shareInvoice),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 3,
                  child: _Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.isClosed
                              ? 'Prendas del pedido'
                              : 'Buscar productos y armar pedido',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (!order.isClosed) ...[
                          const SizedBox(height: 12),
                          SearchField(
                            controller: search,
                            hint:
                                'Buscar por nombre, código, SKU o categoría...',
                            onChanged: onQuery,
                          ),
                          if (query.isNotEmpty)
                            _SearchHits(
                              query: query,
                              orderId: order.id,
                              onAdded: onAdded,
                            ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          'Líneas del pedido (${order.lines.length})',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: order.lines.isEmpty
                              ? const _EmptyLines()
                              : ListView(
                                  children: [
                                    for (final line in order.sortedLines)
                                      _LineTile(
                                        orderId: order.id,
                                        line: line,
                                        readOnly: order.isClosed,
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: _Panel(
                    child: ListView(
                      children: [
                        Text(
                          'Cliente y resumen',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),
                        _CustomerTile(order: order, readOnly: order.isClosed),
                        const SizedBox(height: 16),
                        Text(
                          'Resumen del pedido',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        OrderCalculationCard(order: order),
                        const SizedBox(height: 20),
                        _OrderActions(order: order),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderActions extends StatelessWidget {
  const _OrderActions({required this.order});

  final DraftOrder order;

  @override
  Widget build(BuildContext context) {
    final compact = !AppBreakpoints.isWide(context);
    final stockSaved =
        !order.stockNeedsSave && order.stockReservations.isNotEmpty;
    final String? stockHint;
    if (compact) {
      stockHint = null;
    } else if (order.stockNeedsSave) {
      stockHint = 'Confirmá la reserva para actualizar el stock disponible.';
    } else if (stockSaved) {
      stockHint =
          'Reserva confirmada. Restablecé el stock para devolverlo al disponible.';
    } else {
      stockHint = null;
    }
    final actionSize = compact ? const Size(0, 40) : const Size(0, 48);
    final actionPadding = compact
        ? const EdgeInsets.symmetric(horizontal: 8)
        : const EdgeInsets.symmetric(horizontal: 10);
    final actionStyle = Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600);

    final stockEnabled = order.stockNeedsSave || stockSaved;
    final stockButton = OutlinedButton(
      key: const ValueKey('save-order-stock'),
      onPressed: !stockEnabled
          ? null
          : () {
              if (order.stockNeedsSave) {
                saveOrderStockFlow(context, order);
              } else {
                resetOrderStockFlow(context, order);
              }
            },
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.terracotta,
        minimumSize: compact ? actionSize : const Size.fromHeight(48),
        padding: actionPadding,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: compact ? VisualDensity.compact : null,
        textStyle: actionStyle,
        side: BorderSide(
          color: stockEnabled ? AppColors.terracotta : AppColors.lightBorder,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              stockSaved ? Icons.restart_alt : Icons.inventory_2_outlined,
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(stockSaved ? 'Restablecer stock' : 'Guardar stock'),
          ],
        ),
      ),
    );
    final closeOrInvoice = order.isClosed
        ? OutlinedButton.icon(
            onPressed: () => openInvoice(context, order.id),
            style: OutlinedButton.styleFrom(
              minimumSize: actionSize,
              padding: actionPadding,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: compact ? VisualDensity.compact : null,
              textStyle: actionStyle,
            ),
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Ver factura'),
            ),
          )
        : FilledButton(
            onPressed: order.lines.isEmpty
                ? null
                : () => closeOrderFlow(context, order),
            style: FilledButton.styleFrom(
              minimumSize: actionSize,
              padding: actionPadding,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: compact ? VisualDensity.compact : null,
              textStyle: actionStyle,
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Cerrar pedido'),
            ),
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: order.isClosed
                  ? WhatsAppButton(order: order, compact: true, dense: compact)
                  : stockButton,
            ),
            SizedBox(width: compact ? 6 : 8),
            Expanded(child: closeOrInvoice),
          ],
        ),
        if (stockHint != null) ...[
          const SizedBox(height: 4),
          Text(
            stockHint,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
        ],
        if (order.isClosed) ...[
          SizedBox(height: compact ? 6 : 8),
          ReopenOrderButton(order: order, dense: compact),
        ],
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: child,
    );
  }
}

class _SearchHits extends StatelessWidget {
  const _SearchHits({
    required this.query,
    required this.orderId,
    required this.onAdded,
  });
  final String query;
  final String orderId;
  final VoidCallback onAdded;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final q = query.toLowerCase();
    final hits = store.products
        .where(
          (p) =>
              p.name.toLowerCase().contains(q) ||
              p.matchesCodeQuery(q) ||
              p.brand.toLowerCase().contains(q) ||
              p.categoryLabel.toLowerCase().contains(q) ||
              p.audienceLabel.toLowerCase().contains(q),
        )
        .take(6)
        .toList();
    if (hits.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Sin resultados para agregar'),
      );
    }
    return Column(
      children: [
        for (final product in hits)
          _HitTile(product: product, orderId: orderId, onAdded: onAdded),
      ],
    );
  }
}

String _searchPrice(BuildContext context, Product product) {
  final store = context.watch<AppStore>();
  final view = moneyView(
    showPricesInDollars: store.showPricesInDollars,
    dollarRate: store.dollarRate,
  );
  final shown =
      product.listQuote.amountIn(view, currentRate: store.dollarRate) ??
      product.price;
  if (view == MoneyCurrency.usd) return formatQuotedAmount(shown, view);
  return MoneyFormat.compact(shown);
}

class _HitTile extends StatelessWidget {
  const _HitTile({
    required this.product,
    required this.orderId,
    required this.onAdded,
  });
  final Product product;
  final String orderId;
  final VoidCallback onAdded;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => _pickAndAdd(context, product),
      leading: SizedBox(
        width: 40,
        height: 40,
        child: ProductImage(
          path: product.image,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      title: Text(product.name),
      subtitle: product.onSale
          ? OfferPrice(product: product, prefix: product.sku, quote: true)
          : Text('${product.sku} · ${_searchPrice(context, product)}'),
      trailing: const Icon(Icons.add, color: AppColors.terracotta),
    );
  }

  Future<void> _pickAndAdd(BuildContext context, Product product) async {
    final store = context.read<AppStore>();
    final live = store.productById(product.id) ?? product;
    final variants = await showVariantPickerSheet(context, live);
    if (variants == null || variants.isEmpty || !context.mounted) return;
    var added = false;
    for (final variant in variants) {
      if (store.addToOrder(live, variant, orderId: orderId)) added = true;
    }
    if (added) onAdded();
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.order, this.readOnly = false});
  final DraftOrder order;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final customer = order.customer;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.person_outline,
                size: 16,
                color: AppColors.mutedText,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (customer.detailSubtitle != null)
                    Text(
                      customer.detailSubtitle!,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.slate,
                      ),
                    ),
                ],
              ),
            ),
            if (!readOnly)
              TextButton(
                key: const ValueKey('change-order-customer'),
                onPressed: () => _pickCustomer(context),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  foregroundColor: AppColors.slate,
                  textStyle: textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Cambiar'),
              ),
          ],
        ),
        if (!readOnly)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 2),
            child: Text(
              'Se pedirá confirmación antes de cambiar el cliente.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
          ),
      ],
    );
  }

  Future<void> _pickCustomer(BuildContext context) async {
    final store = context.read<AppStore>();
    final current = order.customer;
    final blocked = {
      for (final open in store.orders)
        if (open.customer.id != current.id) open.customer.id,
    };
    final selected = await showCustomerPicker(
      context,
      blockedCustomerIds: blocked,
      confirmCustomer: (dialogContext, selected) {
        if (selected.id == current.id) return Future.value(true);
        return showAppConfirmDialog(
          context: dialogContext,
          title: 'Cambiar cliente',
          message:
              'El pedido se va a asignar a ${selected.name}. Confirmá para completar el cambio.',
          confirmLabel: 'Confirmar',
          icon: Icons.swap_horiz,
          destructive: false,
        );
      },
    );
    if (selected == null || !context.mounted) return;
    if (selected.id == current.id) return;
    final ok = context.read<AppStore>().selectCustomer(order.id, selected);
    if (!ok) {
      AppSnackBar.show(
        context,
        content: Text('Este cliente ya tiene un pedido abierto.'),
      );
    }
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    required this.orderId,
    required this.line,
    this.readOnly = false,
  });
  final String orderId;
  final OrderLine line;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final available = store.lineSellableStock(orderId, line);
    final outOfStock = !readOnly && available <= 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: outOfStock
              ? AppColors.stockLow.withValues(alpha: 0.45)
              : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: ProductImage(
              path: line.product.image,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.product.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  [
                    if (line.product.categoryLabel.isNotEmpty)
                      line.product.categoryLabel,
                    'SKU: ${line.variantSku}',
                  ].join(' · '),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
                ),
                Text(
                  '${line.variant.size} · ${line.variant.color}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (outOfStock)
                  Text(
                    'Sin stock',
                    key: ValueKey('line-stock-warning-${line.lineKey}'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.stockLow,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (readOnly)
                Text(
                  '×${line.quantity}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                )
              else
                QtyStepper(
                  value: line.quantity,
                  min: 1,
                  max: store.lineQuantityCap(orderId, line),
                  onChanged: (q) => store.setLineQty(orderId, line.lineKey, q),
                ),
              const SizedBox(height: 6),
              _LineUnitPrice(
                line: line,
                readOnly: readOnly,
                onEdit: readOnly
                    ? null
                    : () => _editLineUnitPrice(context, orderId, line),
              ),
              Text(
                formatOrderAmount(
                  line.shownLineTotal(
                    view,
                    currentRate: store.dollarRate,
                    live: line.priceFrozen || line.hasCustomPrice
                        ? null
                        : store.productById(line.product.id),
                  ),
                  view,
                ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (!readOnly)
            IconButton(
              onPressed: () => store.removeLine(orderId, line.lineKey),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
    );
  }
}

class _LineUnitPrice extends StatelessWidget {
  const _LineUnitPrice({
    required this.line,
    required this.readOnly,
    this.onEdit,
  });

  final OrderLine line;
  final bool readOnly;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final live = line.priceFrozen ? null : store.productById(line.product.id);
    final shown = line.shownUnitPrice(
      view,
      currentRate: store.dollarRate,
      live: line.hasCustomPrice ? null : live,
    );
    final followsOffer =
        !line.priceFrozen &&
        !line.hasCustomPrice &&
        (live ?? line.product).onSale;
    final price = followsOffer
        ? OfferPrice(
            product: live ?? line.product,
            quote: true,
            alignment: CrossAxisAlignment.end,
            saleStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.terracotta,
              fontWeight: FontWeight.w800,
            ),
          )
        : Text(
            formatOrderAmount(shown, view),
            style: Theme.of(context).textTheme.bodySmall,
          );
    final listHint = line.hasCustomPrice
        ? Text(
            'Lista: ${formatOrderAmount(line.shownListPrice(view, currentRate: store.dollarRate), view)}',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: AppColors.mutedText),
          )
        : null;
    if (readOnly || onEdit == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [price, ?listHint],
      );
    }
    return InkWell(
      key: const ValueKey('edit-line-price'),
      onTap: onEdit,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                price,
                const SizedBox(width: 4),
                const Icon(
                  Icons.edit_outlined,
                  size: 14,
                  color: AppColors.mutedText,
                ),
              ],
            ),
            ?listHint,
          ],
        ),
      ),
    );
  }
}

Future<void> _editLineUnitPrice(
  BuildContext context,
  String orderId,
  OrderLine line,
) async {
  final result = await showDialog<({double price, MoneyCurrency currency})>(
    context: context,
    builder: (context) => _EditLinePriceDialog(line: line),
  );
  if (result == null || !context.mounted) return;
  context.read<AppStore>().setLineUnitPrice(
    orderId,
    line.lineKey,
    result.price,
    currency: result.currency,
  );
}

class _EditLinePriceDialog extends StatefulWidget {
  const _EditLinePriceDialog({required this.line});

  final OrderLine line;

  @override
  State<_EditLinePriceDialog> createState() => _EditLinePriceDialogState();
}

class _EditLinePriceDialogState extends State<_EditLinePriceDialog> {
  late final TextEditingController _controller;
  late final MoneyCurrency _view;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    _view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final shown = widget.line.shownUnitPrice(
      _view,
      currentRate: store.dollarRate,
      live: widget.line.priceFrozen
          ? null
          : store.productById(widget.line.product.id),
    );
    _controller = TextEditingController(
      text: _view == MoneyCurrency.usd
          ? formatDecimalAmount(shown)
          : MoneyFormat.grouped(shown),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _catalogAmount(double amount, double? rate) {
    return MoneyQuote(
          amount: amount,
          currency: widget.line.product.priceCurrency,
          frozenRate: widget.line.priceFrozen ? widget.line.exchangeRate : null,
        ).amountIn(_view, currentRate: rate) ??
        amount;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final list = _catalogAmount(widget.line.product.price, store.dollarRate);
    final offer = _catalogAmount(
      widget.line.product.sellingPrice,
      store.dollarRate,
    );
    return AlertDialog(
      title: const Text('Precio de venta'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lista: ${formatOrderAmount(list, _view)}',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
          if (widget.line.product.onSale) ...[
            const SizedBox(height: 4),
            Text(
              'Oferta: ${formatOrderAmount(offer, _view)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.terracotta,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('line-unit-price-field'),
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              _view == MoneyCurrency.usd
                  ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                  : MoneyFormat.inputFormatter,
            ],
            decoration: InputDecoration(
              hintText: _view == MoneyCurrency.usd ? 'Ej. 15,50' : 'Ej. 12.500',
              prefixText: _view == MoneyCurrency.usd ? 'US\$ ' : '\$ ',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = _view == MoneyCurrency.usd
                ? parseDollarRate(_controller.text)
                : MoneyFormat.parse(_controller.text)?.toDouble();
            if (parsed == null) return;
            Navigator.pop(context, (price: parsed, currency: _view));
          },
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.order});
  final DraftOrder order;

  @override
  Widget build(BuildContext context) {
    final closed = order.isClosed;
    final color = closed ? AppColors.slate : AppColors.terracotta;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '#${order.orderNumber} / ${order.status.label.toLowerCase()}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _EmptyLines extends StatelessWidget {
  const _EmptyLines();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shopping_bag_outlined, color: AppColors.mutedText),
            const SizedBox(height: 8),
            Text(
              'Todavía no hay prendas en el pedido',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              'Buscá un producto para agregarlo.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
            ),
          ],
        ),
      ),
    );
  }
}
