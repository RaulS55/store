import 'package:url_launcher/url_launcher.dart';

import '../models/order.dart';
import '../models/product.dart';
import 'formatters.dart';
import 'money.dart';

class OrderShare {
  static String message(
    DraftOrder order, {
    bool? includeProductCode,
    MoneyCurrency view = MoneyCurrency.ars,
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    final showCode = includeProductCode ?? order.includeProductCodeInInvoice;
    String money(double value) => formatOrderAmount(value, view);
    final buffer = StringBuffer()
      ..writeln('Hola ${order.customer.name},')
      ..writeln('te envío el resumen de tu pedido ${order.orderNumber}:')
      ..writeln();
    for (final line in order.sortedLines) {
      buffer.writeln(
        '• ${line.quantity}× ${_itemName(line, showCode)} '
        '(${line.variant.size} · ${line.variant.color}) — '
        '${money(_lineAmount(line, view, dollarRate: dollarRate, liveOf: liveOf))}',
      );
    }
    buffer
      ..writeln()
      ..writeln(
        'Subtotal: ${money(order.shownSubtotal(view, currentRate: dollarRate, liveOf: liveOf))}',
      );
    if (order.ivaEnabled) {
      buffer.writeln(
        '${order.ivaLabel}: ${money(order.shownIva(view, currentRate: dollarRate, liveOf: liveOf))}',
      );
    }
    buffer.writeln(
      'Total: ${money(order.shownTotal(view, currentRate: dollarRate, liveOf: liveOf))}',
    );
    for (final line in order.shownPaidLines(view, currentRate: dollarRate)) {
      buffer.writeln('${line.label}: ${money(line.amount)}');
    }
    if (order.paidLines.isNotEmpty) {
      buffer.writeln(
        'Restante: ${money(order.shownRemaining(view, currentRate: dollarRate, liveOf: liveOf))}',
      );
    }
    buffer
      ..writeln()
      ..writeln('Moda Stock');
    return buffer.toString();
  }

  static String _itemName(OrderLine line, bool includeProductCode) {
    final sku = line.product.sku.trim();
    if (!includeProductCode || sku.isEmpty) return line.product.name;
    return '$sku - ${line.product.name}';
  }

  static String _catalogItemName(OrderLine line) {
    final sku = line.variantSku.trim();
    if (sku.isEmpty) return line.product.name;
    return '$sku - ${line.product.name}';
  }

  static Uri? whatsappUri(
    DraftOrder order, {
    bool? includeProductCode,
    MoneyCurrency view = MoneyCurrency.ars,
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    if (order.lines.isEmpty) return null;
    final digits = order.customer.whatsappDigits;
    final text = Uri.encodeComponent(
      message(
        order,
        includeProductCode: includeProductCode,
        view: view,
        dollarRate: dollarRate,
        liveOf: liveOf,
      ),
    );
    if (digits.isEmpty) {
      return Uri.parse('https://wa.me/?text=$text');
    }
    return Uri.parse('https://wa.me/$digits?text=$text');
  }

  static Future<bool> openWhatsApp(
    DraftOrder order, {
    bool? includeProductCode,
    MoneyCurrency view = MoneyCurrency.ars,
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) async {
    return openUri(
      whatsappUri(
        order,
        includeProductCode: includeProductCode,
        view: view,
        dollarRate: dollarRate,
        liveOf: liveOf,
      ),
    );
  }

  /// Opens the customer's WhatsApp chat, without a prefilled order message.
  static Uri? customerChatUri(String? phone) {
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    return Uri.parse('https://wa.me/$digits');
  }

  static Future<bool> openCustomerChat(String? phone) {
    return openUri(customerChatUri(phone));
  }

  static String catalogMessage(
    DraftOrder order, {
    bool updated = false,
    bool awaitingApproval = false,
    List<OrderLine>? addedLines,
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    final number = order.orderNumber.trim();
    final headline = awaitingApproval
        ? (updated
              ? (number.isEmpty
                    ? 'Actualicé la solicitud:'
                    : 'Quiero agregar al pedido $number:')
              : 'Quiero este pedido:')
        : (updated
              ? 'Actualicé el pedido $number:'
              : 'Quiero este pedido $number:');
    final lines = OrderLine.sorted(addedLines ?? order.lines);
    final total = lines.fold<double>(
      0,
      (sum, line) => sum + _pesos(line, dollarRate: dollarRate, liveOf: liveOf),
    );
    final phone = order.customer.phone?.trim() ?? '';
    final buffer = StringBuffer()..writeln('Hola, soy ${order.customer.name}.');
    if (phone.isNotEmpty) {
      buffer.writeln('Mi teléfono es $phone.');
    }
    buffer
      ..writeln(headline)
      ..writeln();
    for (final line in lines) {
      buffer.writeln(
        '• ${line.quantity}× ${_catalogItemName(line)} '
        '(${line.variant.size} · ${line.variant.color}) — '
        '${MoneyFormat.detailed(_pesos(line, dollarRate: dollarRate, liveOf: liveOf))}',
      );
    }
    buffer
      ..writeln()
      ..writeln('Total: ${MoneyFormat.detailed(total)}');
    return buffer.toString();
  }

  static Uri? catalogWhatsAppUri(
    DraftOrder order,
    String? phone, {
    bool updated = false,
    bool awaitingApproval = false,
    List<OrderLine>? addedLines,
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    final lines = addedLines ?? order.lines;
    if (lines.isEmpty) return null;
    final digits = (phone ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    final text = Uri.encodeComponent(
      catalogMessage(
        order,
        updated: updated,
        addedLines: addedLines,
        awaitingApproval: awaitingApproval,
        dollarRate: dollarRate,
        liveOf: liveOf,
      ),
    );
    return Uri.parse('https://wa.me/$digits?text=$text');
  }

  static Future<bool> openCatalogWhatsApp(
    DraftOrder order,
    String? phone, {
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) async {
    return openUri(
      catalogWhatsAppUri(order, phone, dollarRate: dollarRate, liveOf: liveOf),
    );
  }

  static double _lineAmount(
    OrderLine line,
    MoneyCurrency view, {
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    return line.shownLineTotal(
      view,
      currentRate: dollarRate,
      live: _live(line, liveOf),
    );
  }

  /// Catalog texts stay in pesos, including a garment typed in dollars.
  static double _pesos(
    OrderLine line, {
    double? dollarRate,
    Product? Function(String id)? liveOf,
  }) {
    return _lineAmount(
      line,
      MoneyCurrency.ars,
      dollarRate: dollarRate,
      liveOf: liveOf,
    );
  }

  static Product? _live(OrderLine line, Product? Function(String id)? liveOf) {
    if (line.priceFrozen || line.hasCustomPrice) return null;
    return liveOf?.call(line.product.id);
  }

  static Future<bool> openUri(Uri? uri) async {
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
