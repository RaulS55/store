import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/invoice_pdf.dart';
import '../../data/session_store.dart';
import '../../data/order_share.dart';
import '../../models/order.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_confirm_dialog.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/search_field.dart';
import '../customers/customer_sheets.dart';

export '../customers/customer_sheets.dart' show showCustomerPicker;

Future<DraftOrder?> showOrderTargetSheet(BuildContext context) async {
  final store = context.read<AppStore>();
  final selected = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: const _OrderTargetSheet(),
      );
    },
  );
  if (!context.mounted) return null;
  if (selected is DraftOrder) {
    store.setActiveOrder(selected.id);
    return selected;
  }
  if (selected == 'new') {
    final occupied = {for (final order in store.orders) order.customer.id};
    final customer = await showCustomerPicker(
      context,
      blockedCustomerIds: occupied,
    );
    if (customer == null || !context.mounted) return null;
    return context.read<AppStore>().createOrder(customer);
  }
  return null;
}

class _OrderTargetSheet extends StatefulWidget {
  const _OrderTargetSheet();

  @override
  State<_OrderTargetSheet> createState() => _OrderTargetSheetState();
}

class _OrderTargetSheetState extends State<_OrderTargetSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final query = _query.text.trim().toLowerCase();
    final targets = [
      for (final order in store.addTargetOrders)
        if (query.isEmpty || _matchesOrder(order, query)) order,
    ];

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ListTile(title: Text('¿A qué pedido lo agregamos?')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SearchField(
              key: const ValueKey('order-target-search'),
              controller: _query,
              hint: 'Buscar cliente o pedido...',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                ListTile(
                  key: const ValueKey('order-target-new'),
                  leading: const Icon(Icons.add, color: AppColors.terracotta),
                  title: const Text('Nuevo pedido'),
                  subtitle: const Text('Elegí un cliente y creá el pedido'),
                  onTap: () => Navigator.pop(context, 'new'),
                ),
                if (targets.isEmpty && query.isNotEmpty)
                  const ListTile(title: Text('No hay pedidos con ese nombre'))
                else
                  for (final order in targets)
                    _OrderTargetTile(
                      order: order,
                      preferred: store.lastAddedOrderId == order.id,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _matchesOrder(DraftOrder order, String query) {
  return order.customer.name.toLowerCase().contains(query) ||
      order.orderNumber.toLowerCase().contains(query);
}

class _OrderTargetTile extends StatelessWidget {
  const _OrderTargetTile({required this.order, required this.preferred});

  final DraftOrder order;
  final bool preferred;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      key: ValueKey('order-target-${order.id}'),
      leading: Icon(
        preferred ? Icons.history : Icons.assignment_outlined,
        color: preferred ? AppColors.terracotta : null,
      ),
      title: Text(order.customer.name),
      subtitle: Text(
        [
          order.orderNumber,
          '${order.itemCount} prendas',
          if (preferred) 'último usado',
        ].join(' · '),
      ),
      onTap: () => Navigator.pop(context, order),
    );
  }
}

String invoiceRoute(String orderId) => '/pedido/$orderId/facturar';

void openInvoice(BuildContext context, String orderId) {
  context.push(invoiceRoute(orderId));
}

Future<void> cancelOrderWithConfirm({
  required BuildContext context,
  required DraftOrder order,
}) async {
  if (!order.isActive) return;
  final confirmed = await showAppConfirmDialog(
    context: context,
    title: 'Cancelar pedido',
    message: order.stockReservations.isEmpty
        ? '¿Cancelar ${order.orderNumber}? El pedido se elimina y el cliente queda libre para uno nuevo.'
        : '¿Cancelar ${order.orderNumber}? Se libera el stock reservado y el cliente queda libre para uno nuevo.',
    confirmLabel: 'Cancelar pedido',
  );
  if (!confirmed || !context.mounted) return;
  final store = context.read<AppStore>();
  final router = GoRouter.of(context);
  final overlay = Overlay.of(context, rootOverlay: true);
  await WidgetsBinding.instance.endOfFrame;
  if (!context.mounted) return;
  router.go('/pedido');
  try {
    final ok = await store.deleteOrder(order.id);
    if (!ok) {
      AppSnackBar.present(
        overlay,
        content: const Text('No se pudo cancelar el pedido.'),
      );
      return;
    }
  } catch (error, stack) {
    debugPrint('Order cancel failed: $error');
    debugPrint('$stack');
    AppSnackBar.present(
      overlay,
      content: const Text('No se pudo cancelar el pedido.'),
    );
    return;
  }
  AppSnackBar.present(overlay, content: const Text('Pedido cancelado'));
}

typedef InvoiceSharer =
    Future<bool> Function(
      DraftOrder order, {
      bool? includeProductCode,
      bool? includeCustomerName,
      String? businessName,
      Rect? sharePositionOrigin,
    });

class ShareOrderButton extends StatefulWidget {
  const ShareOrderButton({
    super.key,
    required this.order,
    this.shareInvoice = shareInvoicePdf,
  });

  final DraftOrder order;
  final InvoiceSharer shareInvoice;

  @override
  State<ShareOrderButton> createState() => _ShareOrderButtonState();
}

class _ShareOrderButtonState extends State<ShareOrderButton> {
  var _busy = false;

  Rect? _origin() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _share() async {
    if (_busy || widget.order.lines.isEmpty) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      final store = context.read<AppStore>();
      ok = await widget.shareInvoice(
        widget.order,
        includeProductCode: store.includeProductCodeInInvoice,
        includeCustomerName: store.includeCustomerNameInInvoice,
        businessName: context.read<SessionStore?>()?.company?.name,
        sharePositionOrigin: _origin(),
      );
    } catch (error, stack) {
      debugPrint('Invoice share failed: $error');
      debugPrint('$stack');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) return;
    AppSnackBar.show(
      context,
      content: Text('No se pudo compartir la factura.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.order.lines.isNotEmpty && !_busy;
    return IconButton(
      key: const ValueKey('share-order'),
      tooltip: 'Compartir factura',
      onPressed: enabled ? _share : null,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.share_outlined),
    );
  }
}

Future<void> editOrderSenaFlow(BuildContext context, DraftOrder order) async {
  if (!order.isActive) return;
  final result = await showDialog<({double sena, List<OrderPayment> payments})>(
    context: context,
    builder: (context) => _EditOrderSenaDialog(order: order),
  );
  if (result == null || !context.mounted) return;
  final store = context.read<AppStore>();
  store.setOrderSena(order.id, result.sena);
  store.setOrderPayments(order.id, result.payments);
}

class CustomerWhatsAppButton extends StatelessWidget {
  const CustomerWhatsAppButton({super.key, required this.phone});

  final String? phone;

  @override
  Widget build(BuildContext context) {
    final uri = OrderShare.customerChatUri(phone);
    if (uri == null) return const SizedBox.shrink();
    return IconButton(
      key: const ValueKey('order-customer-whatsapp'),
      tooltip: 'WhatsApp',
      onPressed: () => _openCustomerWhatsApp(context, uri),
      icon: const FaIcon(
        FontAwesomeIcons.whatsapp,
        size: 20,
        color: AppColors.whatsapp,
      ),
    );
  }
}

Future<void> _openCustomerWhatsApp(BuildContext context, Uri uri) async {
  final ok = await OrderShare.openUri(uri);
  if (!context.mounted || ok) return;
  AppSnackBar.show(context, content: const Text('No se pudo abrir WhatsApp.'));
}

class OrderSenaButton extends StatelessWidget {
  const OrderSenaButton({super.key, required this.order});

  final DraftOrder order;

  @override
  Widget build(BuildContext context) {
    final paid = order.hasSena || order.hasPayments;
    final tooltip = paid
        ? [
            if (order.hasSena) 'Seña ${MoneyFormat.compact(order.sena ?? 0)}',
            if (order.hasPayments)
              'Pagos ${MoneyFormat.compact(order.paymentsTotal)}',
          ].join(' · ')
        : 'Cargar seña';
    return IconButton(
      key: const ValueKey('edit-order-sena'),
      tooltip: tooltip,
      onPressed: () => editOrderSenaFlow(context, order),
      style: paid
          ? IconButton.styleFrom(foregroundColor: AppColors.terracotta)
          : null,
      icon: const Icon(Icons.payments_outlined),
    );
  }
}

class _EditOrderSenaDialog extends StatefulWidget {
  const _EditOrderSenaDialog({required this.order});

  final DraftOrder order;

  @override
  State<_EditOrderSenaDialog> createState() => _EditOrderSenaDialogState();
}

class _EditOrderSenaDialogState extends State<_EditOrderSenaDialog> {
  final _payments = <OrderPayment>[];
  late final TextEditingController _sena;
  late final TextEditingController _payment;

  @override
  void initState() {
    super.initState();
    _payments.addAll(widget.order.payments);
    _sena = TextEditingController(
      text: MoneyFormat.grouped(widget.order.sena ?? 0),
    );
    _payment = TextEditingController();
  }

  @override
  void dispose() {
    _sena.dispose();
    _payment.dispose();
    super.dispose();
  }

  void _addPending() {
    final amount = MoneyFormat.parse(_payment.text) ?? 0;
    if (amount <= 0) return;
    setState(() {
      _payments.add(
        OrderPayment(amount: amount, createdAt: DateTime.now().toUtc()),
      );
      _payment.clear();
    });
  }

  void _save() {
    final pending = MoneyFormat.parse(_payment.text) ?? 0;
    final payments = [..._payments];
    if (pending > 0) {
      payments.add(
        OrderPayment(amount: pending, createdAt: DateTime.now().toUtc()),
      );
    }
    Navigator.pop(context, (
      sena: MoneyFormat.parse(_sena.text) ?? 0,
      payments: payments,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText);
    return AlertDialog(
      title: const Text('Seña'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cantidad ya pagada. Se usa al facturar y al cerrar el pedido.',
              style: hint,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('edit-order-sena-field'),
              controller: _sena,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [MoneyFormat.inputFormatter],
              decoration: const InputDecoration(
                labelText: 'Seña',
                prefixText: '\$ ',
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 20),
            Text(
              'Pagos',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Cada pago se suma a la seña. El restante descuenta seña y pagos por igual.',
              style: hint,
            ),
            if (_payments.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < _payments.length; i++)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${DateFormatters.short.format(_payments[i].createdAt.toLocal())} · ${MoneyFormat.detailed(_payments[i].amount)}',
                      ),
                    ),
                    IconButton(
                      key: ValueKey('edit-order-payment-delete-$i'),
                      tooltip: 'Quitar pago',
                      onPressed: () => setState(() => _payments.removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('edit-order-payment-field'),
              controller: _payment,
              keyboardType: TextInputType.number,
              inputFormatters: [MoneyFormat.inputFormatter],
              decoration: const InputDecoration(
                labelText: 'Nuevo pago',
                prefixText: '\$ ',
              ),
              onSubmitted: (_) => _addPending(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const ValueKey('edit-order-payment-add'),
                onPressed: _addPending,
                child: const Text('Agregar'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class CancelOrderButton extends StatelessWidget {
  const CancelOrderButton({super.key, required this.order});

  final DraftOrder order;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey('cancel-order'),
      tooltip: 'Cancelar pedido',
      onPressed: () => cancelOrderWithConfirm(context: context, order: order),
      style: IconButton.styleFrom(foregroundColor: AppColors.stockLow),
      icon: const Icon(Icons.delete_outline),
    );
  }
}

Future<void> closeOrderFlow(BuildContext context, DraftOrder order) async {
  if (order.lines.isEmpty || order.isClosed) return;
  final store = context.read<AppStore>();
  final initialSena = order.sena ?? store.senaAmount;
  final sena = await showDialog<double>(
    context: context,
    builder: (context) =>
        _CloseOrderDialog(order: order, initialSena: initialSena),
  );
  if (sena == null || !context.mounted) return;
  final orderId = order.id;
  final ok = context.read<AppStore>().closeOrder(orderId, sena: sena);
  if (!context.mounted) return;
  if (!ok) {
    AppSnackBar.show(
      context,
      content: Text('No hay stock suficiente para cerrar el pedido.'),
    );
    return;
  }
  context.go(invoiceRoute(orderId));
}

class _CloseOrderDialog extends StatefulWidget {
  const _CloseOrderDialog({required this.order, required this.initialSena});

  final DraftOrder order;
  final double initialSena;

  @override
  State<_CloseOrderDialog> createState() => _CloseOrderDialogState();
}

class _CloseOrderDialogState extends State<_CloseOrderDialog> {
  late final TextEditingController _sena;

  @override
  void initState() {
    super.initState();
    _sena = TextEditingController(
      text: MoneyFormat.grouped(widget.initialSena),
    );
  }

  @override
  void dispose() {
    _sena.dispose();
    super.dispose();
  }

  void _accept() {
    Navigator.pop(context, MoneyFormat.parse(_sena.text) ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cerrar pedido'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.order.stockNeedsSave
                ? 'El pedido deja de estar activo. El stock se actualiza y queda en el historial del cliente.'
                : 'El pedido deja de estar activo. El stock ya está reservado y queda en el historial del cliente.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('order-sena-field'),
            controller: _sena,
            keyboardType: TextInputType.number,
            inputFormatters: [MoneyFormat.inputFormatter],
            decoration: const InputDecoration(
              labelText: 'Seña',
              prefixText: '\$ ',
            ),
            onSubmitted: (_) => _accept(),
          ),
          if (widget.order.hasPayments) ...[
            const SizedBox(height: 12),
            Text(
              'Pagos cargados: ${MoneyFormat.detailed(widget.order.paymentsTotal)}. Se mantienen al cerrar.',
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _accept,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}

Future<void> reopenOrderFlow(BuildContext context, DraftOrder order) async {
  if (!order.isClosed) return;
  final confirmed = await showAppConfirmDialog(
    context: context,
    title: 'Reabrir pedido',
    message:
        'El pedido vuelve a estar activo. El stock reservado se mantiene y podés modificar las prendas.',
    confirmLabel: 'Reabrir pedido',
    icon: Icons.lock_open_outlined,
    destructive: false,
  );
  if (!confirmed || !context.mounted) return;
  final orderId = order.id;
  final router = GoRouter.maybeOf(context);
  final result = context.read<AppStore>().reopenOrder(orderId);
  if (!context.mounted) return;
  switch (result) {
    case ReopenOrderResult.reopened:
      AppSnackBar.show(
        context,
        content: Text('Pedido reabierto. El stock sigue reservado.'),
      );
      router?.go('/pedido/$orderId');
    case ReopenOrderResult.customerBusy:
      AppSnackBar.show(
        context,
        content: Text(
          'Este cliente ya tiene un pedido abierto. Cerralo o cancelalo para reabrir este.',
        ),
      );
    case ReopenOrderResult.unchanged:
      return;
  }
}

class ReopenOrderButton extends StatelessWidget {
  const ReopenOrderButton({
    super.key,
    required this.order,
    this.filled = false,
    this.dense = false,
  });

  final DraftOrder order;
  final bool filled;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    void onPressed() => reopenOrderFlow(context, order);
    const child = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('Reabrir pedido'),
    );
    final minSize = dense ? const Size(0, 40) : const Size.fromHeight(48);
    final tapTarget = dense
        ? MaterialTapTargetSize.shrinkWrap
        : MaterialTapTargetSize.padded;
    if (filled) {
      return FilledButton.icon(
        key: const ValueKey('reopen-order'),
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: minSize,
          tapTargetSize: tapTarget,
          visualDensity: dense ? VisualDensity.compact : null,
        ),
        icon: const Icon(Icons.lock_open_outlined, size: 18),
        label: child,
      );
    }
    return OutlinedButton.icon(
      key: const ValueKey('reopen-order'),
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: minSize,
        tapTargetSize: tapTarget,
        visualDensity: dense ? VisualDensity.compact : null,
      ),
      icon: const Icon(Icons.lock_open_outlined, size: 18),
      label: child,
    );
  }
}

Future<void> saveOrderStockFlow(BuildContext context, DraftOrder order) async {
  if (!order.stockNeedsSave) return;
  final result = context.read<AppStore>().saveOrderStock(order.id);
  if (!context.mounted) return;
  final message = switch (result) {
    SaveStockResult.saved => 'Stock reservado. El disponible ya se actualizó.',
    SaveStockResult.unchanged => 'El stock ya estaba actualizado.',
    SaveStockResult.insufficient =>
      'No hay stock suficiente para reservar estas cantidades.',
  };
  AppSnackBar.show(context, content: Text(message));
}

Future<void> resetOrderStockFlow(BuildContext context, DraftOrder order) async {
  if (order.stockNeedsSave || order.stockReservations.isEmpty) return;
  final confirmed = await showAppConfirmDialog(
    context: context,
    title: 'Restablecer stock',
    message:
        'La reserva de stock de este pedido se va a quitar y volverá a estar disponible.',
    confirmLabel: 'Aceptar',
    icon: Icons.inventory_2_outlined,
  );
  if (!confirmed || !context.mounted) return;
  final ok = context.read<AppStore>().resetOrderStock(order.id);
  if (!context.mounted) return;
  AppSnackBar.show(
    context,
    content: Text(
      ok
          ? 'La reserva se quitó. El stock volvió a estar disponible.'
          : 'No se pudo restablecer el stock.',
    ),
  );
}

Future<void> sendOrderWhatsApp(BuildContext context, DraftOrder order) async {
  if (order.lines.isEmpty) return;
  final includeProductCode = context
      .read<AppStore>()
      .includeProductCodeInInvoice;
  final ok = await OrderShare.openWhatsApp(
    order,
    includeProductCode: includeProductCode,
  );
  if (!context.mounted) return;
  if (!ok) {
    AppSnackBar.show(context, content: Text('No se pudo abrir WhatsApp.'));
  }
}

class WhatsAppButton extends StatelessWidget {
  const WhatsAppButton({
    super.key,
    required this.order,
    this.outlined = false,
    this.compact = false,
    this.dense = false,
  });

  final DraftOrder order;
  final bool outlined;
  final bool compact;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final enabled = order.lines.isNotEmpty;
    final child = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.chat, size: 18),
          const SizedBox(width: 6),
          Text(compact ? 'WhatsApp' : 'Enviar por WhatsApp'),
        ],
      ),
    );
    final minSize = dense
        ? const Size(0, 40)
        : compact
        ? const Size(0, 48)
        : const Size.fromHeight(48);
    final padding = compact || dense
        ? const EdgeInsets.symmetric(horizontal: 8)
        : null;
    final textStyle = compact || dense
        ? Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)
        : null;
    if (outlined) {
      return OutlinedButton(
        onPressed: enabled ? () => sendOrderWhatsApp(context, order) : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.whatsapp,
          minimumSize: minSize,
          padding: padding,
          tapTargetSize: dense ? MaterialTapTargetSize.shrinkWrap : null,
          visualDensity: dense ? VisualDensity.compact : null,
          textStyle: textStyle,
          side: BorderSide(
            color: enabled ? AppColors.whatsapp : AppColors.lightBorder,
          ),
        ),
        child: child,
      );
    }
    return FilledButton(
      onPressed: enabled ? () => sendOrderWhatsApp(context, order) : null,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.whatsapp,
        disabledBackgroundColor: AppColors.whatsapp.withValues(alpha: 0.35),
        foregroundColor: Colors.white,
        minimumSize: minSize,
        padding: padding,
        tapTargetSize: dense ? MaterialTapTargetSize.shrinkWrap : null,
        visualDensity: dense ? VisualDensity.compact : null,
        textStyle: textStyle,
      ),
      child: child,
    );
  }
}
