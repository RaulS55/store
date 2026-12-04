import 'customer.dart';
import 'map_date.dart';
import 'map_value.dart';
import 'money.dart';
import 'product.dart';
import 'record_source.dart';
import 'stock_layer.dart';
import 'sync_record.dart';

enum OrderStatus {
  borrador('Activo'),
  cerrado('Cerrado');

  const OrderStatus(this.label);
  final String label;

  static OrderStatus fromStorage(String value) {
    for (final status in OrderStatus.values) {
      if (status.name == value) return status;
    }
    throw FormatException('Unknown order status: $value');
  }
}

class CategoryQty {
  const CategoryQty({required this.category, required this.quantity});

  final ApparelCategory category;
  final int quantity;
}

class StockReservation {
  const StockReservation({
    required this.productId,
    required this.size,
    required this.color,
    required this.quantity,
    this.allocations = const [],
  });

  final String productId;
  final String size;
  final String color;
  final int quantity;
  final List<LotAllocation> allocations;

  String get key => '$productId::$size|$color';

  StockReservation copyWith({
    String? productId,
    String? size,
    String? color,
    int? quantity,
    List<LotAllocation>? allocations,
  }) {
    return StockReservation(
      productId: productId ?? this.productId,
      size: size ?? this.size,
      color: color ?? this.color,
      quantity: quantity ?? this.quantity,
      allocations: allocations ?? this.allocations,
    );
  }

  factory StockReservation.fromMap(Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final rawAllocations = data['allocations'] as List<dynamic>? ?? const [];
    return StockReservation(
      productId: (data['productId'] as String? ?? '').trim(),
      size: data['size'] as String? ?? '',
      color: data['color'] as String? ?? '',
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      allocations: [
        for (final allocation in rawAllocations)
          if (tryCoerceStringKeyMap(allocation) case final allocationMap?)
            LotAllocation.fromMap(allocationMap),
      ],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'size': size,
      'color': color,
      'quantity': quantity,
      if (allocations.isNotEmpty)
        'allocations': [
          for (final allocation in allocations) allocation.toMap(),
        ],
    };
  }
}

class OrderLine {
  const OrderLine({
    required this.product,
    required this.variant,
    required this.quantity,
    this.unitPriceOverride,
    this.overrideCurrency,
    this.priceFrozen = false,
    this.exchangeRate,
  });

  final Product product;
  final ProductVariant variant;
  final int quantity;
  final double? unitPriceOverride;

  /// Currency of [unitPriceOverride]. Absent means the product currency.
  final MoneyCurrency? overrideCurrency;

  /// The charged amount no longer follows the live catalog price.
  final bool priceFrozen;

  /// Peso value of one dollar when this line was fixed.
  final double? exchangeRate;

  String get lineKey => '${product.id}::${variant.key}';

  String get variantSku => product.variantSku(variant);

  /// Talle y color de la línea. Una prenda por kilo no muestra el talle interno.
  String get optionLabel =>
      product.byWeight ? 'Por kilo' : '${variant.size} · ${variant.color}';

  double get listPrice => product.price;

  bool get hasCustomPrice => unitPriceOverride != null;

  MoneyCurrency get _overrideCurrency =>
      overrideCurrency ?? product.priceCurrency;

  double get unitPrice {
    final override = unitPriceOverride;
    if (override == null) return product.sellingPrice;
    if (_overrideCurrency == product.priceCurrency) return override;
    return MoneyQuote(
          amount: override,
          currency: _overrideCurrency,
          frozenRate: exchangeRate,
        ).amountIn(product.priceCurrency, currentRate: exchangeRate) ??
        override;
  }

  double get lineTotal => unitPrice * quantity;

  /// Unit amount in [view]. A frozen line keeps its rate. A draft uses [live].
  double shownUnitPrice(
    MoneyCurrency view, {
    double? currentRate,
    Product? live,
  }) {
    final MoneyQuote quote;
    if (hasCustomPrice) {
      quote = MoneyQuote(
        amount: unitPriceOverride!,
        currency: _overrideCurrency,
        frozenRate: exchangeRate,
      );
    } else if (priceFrozen) {
      quote = MoneyQuote(
        amount: product.sellingPrice,
        currency: product.priceCurrency,
        frozenRate: exchangeRate,
      );
    } else {
      quote = (live ?? product).sellingQuote;
    }
    return quote.amountIn(view, currentRate: currentRate) ??
        (hasCustomPrice ? unitPriceOverride! : (live ?? product).sellingPrice);
  }

  double shownLineTotal(
    MoneyCurrency view, {
    double? currentRate,
    Product? live,
  }) {
    return shownUnitPrice(view, currentRate: currentRate, live: live) *
        quantity;
  }

  double shownListPrice(MoneyCurrency view, {double? currentRate}) {
    return MoneyQuote(
          amount: product.price,
          currency: product.priceCurrency,
          frozenRate: priceFrozen ? exchangeRate : null,
        ).amountIn(view, currentRate: currentRate) ??
        product.price;
  }

  OrderLine copyWith({
    Product? product,
    ProductVariant? variant,
    int? quantity,
    double? unitPriceOverride,
    MoneyCurrency? overrideCurrency,
    bool? priceFrozen,
    Object? exchangeRate = _unset,
    bool clearUnitPriceOverride = false,
    bool clearOverrideCurrency = false,
    bool clearExchangeRate = false,
  }) {
    return OrderLine(
      product: product ?? this.product,
      variant: variant ?? this.variant,
      quantity: quantity ?? this.quantity,
      unitPriceOverride: clearUnitPriceOverride
          ? null
          : (unitPriceOverride ?? this.unitPriceOverride),
      overrideCurrency: clearUnitPriceOverride || clearOverrideCurrency
          ? null
          : (overrideCurrency ?? this.overrideCurrency),
      priceFrozen: priceFrozen ?? this.priceFrozen,
      exchangeRate: clearExchangeRate
          ? null
          : identical(exchangeRate, _unset)
          ? this.exchangeRate
          : exchangeRate as double?,
    );
  }

  factory OrderLine.fromMap(Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final productMap = coerceStringKeyMap(data['product']);
    final productId = (productMap['id'] as String?)?.trim() ?? '';
    final variantMap = coerceStringKeyMap(data['variant']);
    final rawCurrency = data['overrideCurrency'] as String?;
    return OrderLine(
      product: Product.fromMap(productId, productMap),
      variant: ProductVariant.fromMap(variantMap),
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      unitPriceOverride: (data['unitPriceOverride'] as num?)?.toDouble(),
      overrideCurrency: rawCurrency == null
          ? null
          : MoneyCurrency.fromStorage(rawCurrency),
      priceFrozen: data['priceFrozen'] == true,
      exchangeRate: (data['exchangeRate'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'product': product.toMap(),
      'variant': variant.toMap(),
      'quantity': quantity,
      if (unitPriceOverride != null) 'unitPriceOverride': unitPriceOverride,
      if (overrideCurrency != null) 'overrideCurrency': overrideCurrency!.name,
      if (priceFrozen) 'priceFrozen': true,
      if (exchangeRate != null) 'exchangeRate': exchangeRate,
    };
  }

  static int compare(OrderLine a, OrderLine b) {
    final byProduct = a.product.name.toLowerCase().compareTo(
      b.product.name.toLowerCase(),
    );
    if (byProduct != 0) return byProduct;
    final byId = a.product.id.compareTo(b.product.id);
    if (byId != 0) return byId;
    return ProductVariant.compare(a.variant, b.variant);
  }

  static List<OrderLine> sorted(Iterable<OrderLine> lines) {
    return [...lines]..sort(compare);
  }

  /// Adds [added] onto [current] by [lineKey], summing quantities.
  static List<OrderLine> mergeAdded(
    Iterable<OrderLine> current,
    Iterable<OrderLine> added, {
    int maxLines = 50,
  }) {
    final byKey = <String, OrderLine>{};
    for (final line in current) {
      if (line.quantity <= 0) continue;
      byKey[line.lineKey] = line;
    }
    for (final line in added) {
      if (line.quantity <= 0) continue;
      final existing = byKey[line.lineKey];
      if (existing == null) {
        if (byKey.length >= maxLines) continue;
        byKey[line.lineKey] = line;
      } else {
        byKey[line.lineKey] = existing.copyWith(
          quantity: existing.quantity + line.quantity,
        );
      }
    }
    return sorted(byKey.values);
  }
}

class OrderPayment {
  const OrderPayment({
    required this.amount,
    required this.createdAt,
    this.currency = MoneyCurrency.ars,
    this.exchangeRate,
  });

  final double amount;
  final DateTime createdAt;
  final MoneyCurrency currency;
  final double? exchangeRate;

  MoneyQuote get quote =>
      MoneyQuote(amount: amount, currency: currency, frozenRate: exchangeRate);

  double shownAmount(MoneyCurrency view, {double? currentRate}) {
    return quote.amountIn(view, currentRate: currentRate) ?? amount;
  }

  factory OrderPayment.fromMap(Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final raw = (data['amount'] as num?)?.toDouble() ?? 0;
    return OrderPayment(
      amount: raw.isFinite && raw > 0 ? raw : 0,
      createdAt:
          parseOptionalMapDate(data['createdAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      currency: MoneyCurrency.fromStorage(data['currency'] as String?),
      exchangeRate: (data['exchangeRate'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'amount': amount,
      'createdAt': createdAt.toUtc().toIso8601String(),
      if (currency != MoneyCurrency.ars) 'currency': currency.name,
      if (exchangeRate != null) 'exchangeRate': exchangeRate,
    };
  }
}

const _unset = Object();

class DraftOrder {
  DraftOrder({
    required this.id,
    required this.orderNumber,
    required this.customer,
    List<OrderLine>? lines,
    this.status = OrderStatus.borrador,
    List<StockReservation>? stockReservations,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.closedAt,
    this.deletedAt,
    this.ivaEnabled = false,
    this.ivaPercent = 21,
    this.includeProductCodeInInvoice = true,
    this.includeCustomerNameInInvoice = false,
    this.sena,
    this.senaCurrency = MoneyCurrency.ars,
    this.senaExchangeRate,
    List<OrderPayment>? payments,
    this.source = RecordSource.staff,
  }) : lines = lines ?? <OrderLine>[],
       stockReservations = stockReservations ?? <StockReservation>[],
       payments = payments ?? <OrderPayment>[],
       createdAt = createdAt ?? DateTime.now().toUtc(),
       updatedAt = updatedAt ?? createdAt ?? DateTime.now().toUtc();

  final String id;
  final String orderNumber;
  Customer customer;
  final List<OrderLine> lines;
  List<StockReservation> stockReservations;
  OrderStatus status;
  final DateTime createdAt;
  DateTime updatedAt;
  DateTime? closedAt;
  DateTime? deletedAt;
  bool ivaEnabled;
  double ivaPercent;
  bool includeProductCodeInInvoice;
  bool includeCustomerNameInInvoice;
  double? sena;
  MoneyCurrency senaCurrency;
  double? senaExchangeRate;
  final List<OrderPayment> payments;
  RecordSource source;

  bool get isClosed => status == OrderStatus.cerrado;

  bool get isActive => status == OrderStatus.borrador;

  bool get isDeleted => deletedAt != null;

  bool get isCatalog => source == RecordSource.catalog;

  int reservedQuantity(String productId, String size, String color) {
    var total = 0;
    for (final hold in stockReservations) {
      if (hold.productId == productId &&
          hold.size == size &&
          hold.color == color) {
        total += hold.quantity;
      }
    }
    return total;
  }

  bool get stockNeedsSave {
    if (!isActive) return false;
    final current = <String, int>{};
    for (final line in lines) {
      current[line.lineKey] = (current[line.lineKey] ?? 0) + line.quantity;
    }
    final reserved = <String, int>{};
    for (final hold in stockReservations) {
      if (hold.quantity <= 0) continue;
      reserved[hold.key] = (reserved[hold.key] ?? 0) + hold.quantity;
    }
    if (current.length != reserved.length) return true;
    for (final entry in current.entries) {
      if (reserved[entry.key] != entry.value) return true;
    }
    return false;
  }

  List<OrderLine> get sortedLines => OrderLine.sorted(lines);

  int get itemCount => lines.fold(0, (sum, line) => sum + line.quantity);

  double get subtotal => lines.fold(0, (sum, line) => sum + line.lineTotal);

  double get ivaRate => ivaEnabled ? ivaPercent / 100 : 0;

  double get iva => subtotal * ivaRate;

  double get total => subtotal + iva;

  bool get hasSena => (sena ?? 0) > 0;

  double get paymentsTotal =>
      payments.fold(0, (sum, payment) => sum + payment.amount);

  bool get hasPayments => paymentsTotal > 0;

  /// Deposit and partial payments, in the order they should be shown.
  List<({String label, double amount})> get paidLines {
    final entries = <({String label, double amount})>[];
    if (hasSena) {
      entries.add((label: 'Seña', amount: sena ?? 0));
    }
    final amounts = [
      for (final payment in payments)
        if (payment.amount > 0) payment.amount,
    ];
    for (var i = 0; i < amounts.length; i++) {
      entries.add((
        label: amounts.length == 1 ? 'Pago' : 'Pago ${i + 1}',
        amount: amounts[i],
      ));
    }
    return entries;
  }

  /// Deposit and payments converted into [view]. Labels match [paidLines].
  List<({String label, double amount})> shownPaidLines(
    MoneyCurrency view, {
    double? currentRate,
  }) {
    final entries = <({String label, double amount})>[];
    final deposit = shownSena(view, currentRate: currentRate);
    if (deposit > 0) {
      entries.add((label: 'Seña', amount: deposit));
    }
    final amounts = [
      for (final payment in payments)
        if (payment.amount > 0)
          payment.shownAmount(view, currentRate: currentRate),
    ];
    for (var i = 0; i < amounts.length; i++) {
      entries.add((
        label: amounts.length == 1 ? 'Pago' : 'Pago ${i + 1}',
        amount: amounts[i],
      ));
    }
    return entries;
  }

  double get paid => paidLines.fold(0, (sum, line) => sum + line.amount);

  Product? _liveFor(OrderLine line, Product? Function(String id)? liveOf) {
    if (line.priceFrozen || line.hasCustomPrice) return null;
    return liveOf?.call(line.product.id);
  }

  double shownSubtotal(
    MoneyCurrency view, {
    double? currentRate,
    Product? Function(String id)? liveOf,
  }) {
    var sum = 0.0;
    for (final line in lines) {
      sum += line.shownLineTotal(
        view,
        currentRate: currentRate,
        live: _liveFor(line, liveOf),
      );
    }
    return sum;
  }

  double shownIva(
    MoneyCurrency view, {
    double? currentRate,
    Product? Function(String id)? liveOf,
  }) {
    return shownSubtotal(view, currentRate: currentRate, liveOf: liveOf) *
        ivaRate;
  }

  double shownTotal(
    MoneyCurrency view, {
    double? currentRate,
    Product? Function(String id)? liveOf,
  }) {
    final base = shownSubtotal(view, currentRate: currentRate, liveOf: liveOf);
    return base + base * ivaRate;
  }

  double shownSena(MoneyCurrency view, {double? currentRate}) {
    final amount = sena ?? 0;
    if (amount <= 0) return 0;
    return MoneyQuote(
          amount: amount,
          currency: senaCurrency,
          frozenRate: senaExchangeRate,
        ).amountIn(view, currentRate: currentRate) ??
        amount;
  }

  double shownPaid(MoneyCurrency view, {double? currentRate}) {
    var sum = shownSena(view, currentRate: currentRate);
    for (final payment in payments) {
      if (payment.amount <= 0) continue;
      sum += payment.shownAmount(view, currentRate: currentRate);
    }
    return sum;
  }

  double shownRemaining(
    MoneyCurrency view, {
    double? currentRate,
    Product? Function(String id)? liveOf,
  }) {
    return shownTotal(view, currentRate: currentRate, liveOf: liveOf) -
        shownPaid(view, currentRate: currentRate);
  }

  /// Sale value of stock already reserved. Unsaved line quantities are excluded.
  double get reservedValue {
    final linesByKey = {for (final line in lines) line.lineKey: line};
    var value = 0.0;
    for (final hold in stockReservations) {
      if (hold.quantity <= 0) continue;
      final line = linesByKey[hold.key];
      if (line == null) continue;
      value += line.unitPrice * hold.quantity;
    }
    return value;
  }

  /// Reserved sale value still uncovered by the deposit and payments.
  double get reservedDue => reservedValue - paid;

  double get remaining => total - paid;

  String get ivaLabel => 'IVA ($_ivaPercentText%)';

  String get _ivaPercentText {
    if (ivaPercent == ivaPercent.roundToDouble()) {
      return ivaPercent.toInt().toString();
    }
    return ivaPercent.toString();
  }

  List<CategoryQty> get categorySummary {
    final counts = <ApparelCategory, int>{};
    for (final line in lines) {
      final category = line.product.category;
      if (category == null) continue;
      counts[category] = (counts[category] ?? 0) + line.quantity;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final entry in entries)
        CategoryQty(category: entry.key, quantity: entry.value),
    ];
  }

  factory DraftOrder.fromMap(String id, Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final record = SyncRecord.fromMap(id, data);
    final customerMap = coerceStringKeyMap(data['customer']);
    final customerId = (customerMap['id'] as String?)?.trim() ?? '';
    final rawLines = data['lines'] as List<dynamic>? ?? const [];
    final rawHolds = data['stockReservations'] as List<dynamic>? ?? const [];
    final rawPayments = data['payments'] as List<dynamic>? ?? const [];
    final payments = <OrderPayment>[
      for (final raw in rawPayments)
        if (raw is Map) OrderPayment.fromMap(coerceStringKeyMap(raw)),
    ].where((payment) => payment.amount > 0).toList();
    final rawStatus = data['status'] as String? ?? OrderStatus.borrador.name;
    return DraftOrder(
      id: record.id,
      orderNumber: (data['orderNumber'] as String? ?? '').trim(),
      customer: Customer.fromMap(customerId, customerMap),
      lines: [
        for (final line in rawLines)
          if (line is Map) OrderLine.fromMap(coerceStringKeyMap(line)),
      ],
      stockReservations: [
        for (final hold in rawHolds)
          if (hold is Map) StockReservation.fromMap(coerceStringKeyMap(hold)),
      ],
      status: OrderStatus.fromStorage(rawStatus),
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      closedAt: parseOptionalMapDate(data['closedAt']),
      deletedAt: record.deletedAt,
      ivaEnabled: data['ivaEnabled'] as bool? ?? false,
      ivaPercent: (data['ivaPercent'] as num?)?.toDouble() ?? 21,
      includeProductCodeInInvoice:
          data['includeProductCodeInInvoice'] as bool? ?? true,
      includeCustomerNameInInvoice:
          data['includeCustomerNameInInvoice'] as bool? ?? false,
      sena: data.containsKey('sena')
          ? (data['sena'] as num?)?.toDouble()
          : null,
      senaCurrency: MoneyCurrency.fromStorage(data['senaCurrency'] as String?),
      senaExchangeRate: (data['senaExchangeRate'] as num?)?.toDouble(),
      payments: payments,
      source: RecordSource.fromStorage(data['source'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      ...SyncRecord(
        id: id,
        createdAt: createdAt,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      ).toMap(),
      'orderNumber': orderNumber.trim(),
      'customer': customer.toMap(),
      'lines': [for (final line in lines) line.toMap()],
      'stockReservations': [for (final hold in stockReservations) hold.toMap()],
      'status': status.name,
      'closedAt': closedAt?.toUtc().toIso8601String(),
      'ivaEnabled': ivaEnabled,
      'ivaPercent': ivaPercent,
      'includeProductCodeInInvoice': includeProductCodeInInvoice,
      'includeCustomerNameInInvoice': includeCustomerNameInInvoice,
      if (sena != null) 'sena': sena,
      if (senaCurrency != MoneyCurrency.ars) 'senaCurrency': senaCurrency.name,
      if (senaExchangeRate != null) 'senaExchangeRate': senaExchangeRate,
      if (payments.isNotEmpty)
        'payments': [for (final payment in payments) payment.toMap()],
      'source': source.name,
    };
  }
}
