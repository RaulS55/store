import '../models/customer.dart';
import '../models/order.dart';
import 'formatters.dart';

class InvoiceLineGroup {
  const InvoiceLineGroup(this.lines, {this.displayUnitPrice});

  final List<OrderLine> lines;
  final double? displayUnitPrice;

  OrderLine get first => lines.first;

  int get quantity => lines.fold(0, (sum, line) => sum + line.quantity);

  double get unitPrice => displayUnitPrice ?? first.unitPrice;

  double get total => displayUnitPrice == null
      ? lines.fold<double>(0, (sum, line) => sum + line.lineTotal)
      : displayUnitPrice! * quantity;
}

class InvoiceDocument {
  static const summaryLabel = 'RESUMEN DE FACTURA';
  static const credit = 'by MODA STOCK';

  static String businessTitle(String? name) {
    final trimmed = name?.trim() ?? '';
    return (trimmed.isEmpty ? 'Moda Stock' : trimmed).toUpperCase();
  }

  static String get subtitle => '$summaryLabel $credit';

  static DateTime issuedAt(DraftOrder order) =>
      order.closedAt ?? order.createdAt;

  static String issuedAtLabel(DraftOrder order) =>
      DateFormatters.invoice.format(issuedAt(order));

  static String? customerName(Customer customer) {
    final value = customer.name.trim();
    return value.isEmpty ? null : value;
  }

  static String? phone(Customer customer) {
    final value = customer.phone?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  static String? cuit(Customer customer) {
    final value = customer.cuit?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  static String? condition(Customer customer) => customer.taxCondition?.label;

  static List<InvoiceLineGroup> groupedLines(
    Iterable<OrderLine> lines, {
    double Function(OrderLine line)? unitPriceOf,
  }) {
    final groups = <InvoiceLineGroup>[];
    List<OrderLine>? current;
    for (final line in lines) {
      if (current == null) {
        current = [line];
        continue;
      }
      final last = current.last;
      final lastPrice = unitPriceOf?.call(last) ?? last.unitPrice;
      final price = unitPriceOf?.call(line) ?? line.unitPrice;
      if (last.product.id == line.product.id && lastPrice == price) {
        current.add(line);
      } else {
        groups.add(
          InvoiceLineGroup(
            current,
            displayUnitPrice: unitPriceOf?.call(current.first),
          ),
        );
        current = [line];
      }
    }
    if (current != null && current.isNotEmpty) {
      groups.add(
        InvoiceLineGroup(
          current,
          displayUnitPrice: unitPriceOf?.call(current.first),
        ),
      );
    }
    return groups;
  }

  static String lineTitle(OrderLine line, {required bool includeProductCode}) {
    return [
      if (includeProductCode && line.product.sku.trim().isNotEmpty)
        line.product.sku.trim(),
      line.product.name,
    ].join(' - ').toUpperCase();
  }

  static String lineDetail(OrderLine line) {
    if (line.product.byWeight) {
      return [
        if (line.product.categoryLabel.isNotEmpty) line.product.categoryLabel,
        'Por kilo',
      ].join(' · ');
    }
    return [
      if (line.product.categoryLabel.isNotEmpty) line.product.categoryLabel,
      'Talle ${line.variant.size}',
      line.variant.color,
    ].join(' · ');
  }

  static String combinationDetail(OrderLine line) {
    final detail = lineDetail(line);
    if (line.quantity <= 1) return detail;
    return '$detail ×${line.quantity}';
  }

  static String filename(DraftOrder order) {
    final raw = order.orderNumber.trim().isEmpty
        ? order.id
        : order.orderNumber.trim();
    final safe = raw.replaceAll(RegExp(r'[^\w.\-]+'), '-');
    return 'factura-$safe.pdf';
  }
}
