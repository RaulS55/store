import 'lot.dart';
import 'money.dart';
import 'order.dart';
import 'product.dart';
import 'stock_layer.dart';

/// Prendas de un talle dentro de un lote: sin vender, reservadas y vendidas.
class LotSizeCount {
  const LotSizeCount({
    required this.size,
    required this.available,
    required this.reserved,
    required this.sold,
  });

  final String size;
  final int available;
  final int reserved;
  final int sold;

  int get total => available + reserved + sold;

  String get label => lotSizeLabel(size);

  String get detail =>
      '$available sin vender · ${_plural(reserved, 'reservada', 'reservadas')} · ${_plural(sold, 'vendida', 'vendidas')}';
}

String _plural(int count, String one, String many) {
  return '$count ${count == 1 ? one : many}';
}

/// Prendas de una categoría dentro de un lote.
class LotCategoryCount {
  const LotCategoryCount({
    required this.category,
    required this.available,
    required this.reserved,
    required this.sold,
  });

  final String category;
  final int available;
  final int reserved;
  final int sold;

  int get total => available + reserved + sold;
}

class _SizeTally {
  int available = 0;
  int reserved = 0;
  int sold = 0;

  int get total => available + reserved + sold;
}

class LotStats {
  const LotStats({
    required this.garmentUnits,
    required this.availableUnits,
    required this.reservedUnits,
    required this.soldUnits,
    required this.sizes,
    required this.categories,
    required this.unitPrice,
    required this.soldValue,
    required this.reservedValue,
    required this.availableValue,
    required this.garmentValue,
    required this.expectedValue,
    required this.recoveryRemainingPercent,
    required this.currentProfit,
    required this.expectedProfit,
  });

  final int garmentUnits;
  final int availableUnits;
  final int reservedUnits;
  final int soldUnits;
  final List<LotSizeCount> sizes;
  final List<LotCategoryCount> categories;
  final double? unitPrice;
  final double soldValue;
  final double reservedValue;
  final double availableValue;
  final double garmentValue;
  final double expectedValue;
  final double recoveryRemainingPercent;
  final double currentProfit;
  final double expectedProfit;

  /// Porcentaje del precio del lote ya cubierto con lo vendido.
  double get recoveredPercent {
    final value = 100 - recoveryRemainingPercent;
    if (value <= 0) return 0;
    if (value >= 100) return 100;
    return value;
  }

  /// Plata cobrada en la app por las prendas vendidas de este lote.
  double get soldInAppValue {
    final value = garmentValue - reservedValue - availableValue;
    return value < 0 ? 0 : value;
  }
}

LotStats computeLotStats({
  required Lot lot,
  required List<Product> products,
  required List<DraftOrder> openOrders,
  required List<DraftOrder> closedOrders,
  MoneyCurrency view = MoneyCurrency.ars,
  double? currentRate,
  bool countReservedAsSold = false,
}) {
  final live = <String, Product>{};
  for (final product in products) {
    if (product.isDeleted) continue;
    live[product.id] = product;
  }

  final sizeCounts = <String, _SizeTally>{};
  final categoryCounts = <String, _SizeTally>{};
  var availableUnits = 0;
  var availableValue = 0.0;
  for (final product in live.values) {
    final units = product.unitsInLot(lot.id);
    if (units <= 0) continue;
    availableUnits += units;
    availableValue += _shown(product.sellingQuote, view, currentRate) * units;
    _tallyCategory(categoryCounts, product).available += units;
    for (final variant in product.variants) {
      var sizeUnits = 0;
      for (final layer in product.layersOf(variant)) {
        if (layer.lotId == lot.id && layer.quantity > 0) {
          sizeUnits += layer.quantity;
        }
      }
      if (sizeUnits <= 0) continue;
      _tally(sizeCounts, variant.size).available += sizeUnits;
    }
  }

  var reservedUnits = 0;
  var reservedValue = 0.0;
  for (final order in openOrders) {
    if (order.isDeleted || !order.isActive) continue;
    final linesByKey = {for (final line in order.lines) line.lineKey: line};
    for (final hold in order.stockReservations) {
      if (hold.quantity <= 0) continue;
      final product = live[hold.productId];
      if (product == null) continue;
      final line = linesByKey[hold.key];
      final units = unitsForLot(
        lotId: lot.id,
        hold: hold,
        line: line,
        product: product,
      );
      if (units <= 0) continue;
      reservedUnits += units;
      _tally(sizeCounts, hold.size).reserved += units;
      _tallyCategory(categoryCounts, product).reserved += units;
      final unitPrice = line == null
          ? _shown(product.sellingQuote, view, currentRate)
          : _lineUnit(line, view, currentRate);
      reservedValue += unitPrice * units;
    }
  }

  var soldUnits = 0;
  var soldValue = 0.0;
  for (final order in closedOrders) {
    if (order.isDeleted || !order.isClosed) continue;
    final holdsByKey = {
      for (final hold in order.stockReservations) hold.key: hold,
    };
    for (final line in order.lines) {
      if (line.quantity <= 0) continue;
      final product = live[line.product.id];
      if (product == null) continue;
      final units = unitsForLot(
        lotId: lot.id,
        hold: holdsByKey[line.lineKey],
        line: line,
        product: product,
      );
      if (units <= 0) continue;
      soldUnits += units;
      _tally(sizeCounts, line.variant.size).sold += units;
      _tallyCategory(categoryCounts, product).sold += units;
      soldValue += _lineUnit(line, view, currentRate) * units;
    }
  }

  if (countReservedAsSold) {
    for (final tally in sizeCounts.values) {
      tally.sold += tally.reserved;
      tally.reserved = 0;
    }
    for (final tally in categoryCounts.values) {
      tally.sold += tally.reserved;
      tally.reserved = 0;
    }
    soldUnits += reservedUnits;
    soldValue += reservedValue;
    reservedUnits = 0;
    reservedValue = 0;
  }

  final appSales = soldValue;
  final elsewhere = lot.shownSoldElsewhere(view, currentRate: currentRate);
  final cost = lot.shownEffectiveCost(view, currentRate: currentRate);
  final recovered = appSales + elsewhere;
  final garmentValue = availableValue + reservedValue + appSales;
  final expectedValue = garmentValue + elsewhere;
  final quantity = lot.quantity;
  final rawUnit = quantity != null && quantity > 0
      ? lot.effectiveUnitCost
      : null;
  final unitPrice = rawUnit == null
      ? null
      : _shown(
          MoneyQuote(
            amount: rawUnit,
            currency: lot.costCurrency,
            frozenRate: lot.costExchangeRate,
          ),
          view,
          currentRate,
        );

  return LotStats(
    garmentUnits: availableUnits + reservedUnits + soldUnits,
    availableUnits: availableUnits,
    reservedUnits: reservedUnits,
    soldUnits: soldUnits,
    sizes: _sizeCountsOf(sizeCounts),
    categories: _categoryCountsOf(categoryCounts),
    unitPrice: unitPrice,
    soldValue: recovered,
    reservedValue: reservedValue,
    availableValue: availableValue,
    garmentValue: garmentValue,
    expectedValue: expectedValue,
    recoveryRemainingPercent: _remainingPercent(cost, recovered),
    currentProfit: recovered > cost ? recovered - cost : 0,
    expectedProfit: expectedValue > cost ? expectedValue - cost : 0,
  );
}

double _shown(MoneyQuote quote, MoneyCurrency view, double? currentRate) {
  return quote.amountIn(view, currentRate: currentRate) ?? quote.amount;
}

double _lineUnit(OrderLine line, MoneyCurrency view, double? currentRate) {
  if (line.priceFrozen || line.hasCustomPrice) {
    return line.shownUnitPrice(view, currentRate: currentRate);
  }
  return _shown(
    MoneyQuote(
      amount: line.product.sellingPrice,
      currency: line.product.priceCurrency,
    ),
    view,
    currentRate,
  );
}

_SizeTally _tally(Map<String, _SizeTally> counts, String size) {
  return counts.putIfAbsent(ApparelSizes.resolve(size), _SizeTally.new);
}

const _uncategorized = 'Sin categoría';

String lotSizeLabel(String size) {
  final trimmed = ApparelSizes.resolve(size).trim();
  return trimmed.isEmpty ? 'Sin talle' : trimmed;
}

String lotCategoryLabel(Product product) {
  final label = product.categoryLabel.trim();
  return label.isEmpty ? _uncategorized : label;
}

_SizeTally _tallyCategory(Map<String, _SizeTally> counts, Product product) {
  return counts.putIfAbsent(lotCategoryLabel(product), _SizeTally.new);
}

List<LotCategoryCount> _categoryCountsOf(Map<String, _SizeTally> counts) {
  final labels = counts.keys.toList()..sort(_compareCategories);
  return [
    for (final label in labels)
      if (counts[label]!.total > 0)
        LotCategoryCount(
          category: label,
          available: counts[label]!.available,
          reserved: counts[label]!.reserved,
          sold: counts[label]!.sold,
        ),
  ];
}

int _compareCategories(String a, String b) {
  if (a == _uncategorized) return 1;
  if (b == _uncategorized) return -1;
  return a.toLowerCase().compareTo(b.toLowerCase());
}

List<LotSizeCount> _sizeCountsOf(Map<String, _SizeTally> counts) {
  return [
    for (final size in ApparelSizes.sorted(counts.keys))
      if (counts[size]!.total > 0)
        LotSizeCount(
          size: size,
          available: counts[size]!.available,
          reserved: counts[size]!.reserved,
          sold: counts[size]!.sold,
        ),
  ];
}

/// Units of [lotId] in a reservation, or in the line when the order is older
/// and does not record which lot the units came from.
///
/// A garment assigned to one lot counts there, including sales closed while
/// it still carried another lot. Units split across several lots stay with
/// the lot recorded on the order.
int unitsForLot({
  required String lotId,
  required StockReservation? hold,
  required OrderLine? line,
  required Product? product,
}) {
  final assigned = _singleAssignedLot(product);
  if (assigned != null) {
    if (assigned != lotId) return 0;
    if (hold != null && hold.quantity > 0) return hold.quantity;
    return line?.quantity ?? 0;
  }
  final allocations = hold?.allocations ?? const <LotAllocation>[];
  if (allocations.any((allocation) => allocation.quantity > 0)) {
    var sum = 0;
    for (final allocation in allocations) {
      if (allocation.quantity <= 0) continue;
      if (_lotAfterCorrection(product, allocation) == lotId) {
        sum += allocation.quantity;
      }
    }
    return sum;
  }
  final snapshot = line?.product.lotId.trim() ?? '';
  final fallback = snapshot.isNotEmpty
      ? snapshot
      : (product?.persistedLotId ?? '');
  if (fallback != lotId) return 0;
  if (hold != null) return hold.quantity;
  return line?.quantity ?? 0;
}

/// The only lot this garment belongs to, or null when its stock is split.
String? _singleAssignedLot(Product? product) {
  if (product == null) return null;
  final holdings = product.lotHoldings;
  if (holdings.length > 1) return null;
  if (holdings.length == 1) return holdings.single.lotId;
  final id = product.persistedLotId.trim();
  return id.isEmpty ? null : id;
}

/// Lot that owns [allocation] after a correction that kept the receipt date.
///
/// Stays on [LotAllocation.lotId] when that receipt is gone, still on its
/// original lot, or split across more than one lot.
String _lotAfterCorrection(Product? product, LotAllocation allocation) {
  if (product == null) return allocation.lotId;
  String? current;
  for (final variant in product.variants) {
    for (final layer in product.layersOf(variant)) {
      if (layer.quantity <= 0) continue;
      final id = layer.lotId.trim();
      if (id.isEmpty) continue;
      if (!StockLayers.sameMoment(layer.receivedAt, allocation.receivedAt)) {
        continue;
      }
      if (current != null && current != id) return allocation.lotId;
      current = id;
    }
  }
  if (current == null || current == allocation.lotId) return allocation.lotId;
  return current;
}

/// Prenda que aporta unidades a un talle o a una categoría del lote.
class LotGarmentShare {
  const LotGarmentShare({
    required this.product,
    required this.available,
    required this.reserved,
    required this.sold,
  });

  final Product product;
  final int available;
  final int reserved;
  final int sold;

  int get total => available + reserved + sold;

  String get detail {
    final parts = <String>[
      if (available > 0) '$available sin vender',
      if (reserved > 0) _plural(reserved, 'reservada', 'reservadas'),
      if (sold > 0) _plural(sold, 'vendida', 'vendidas'),
    ];
    return parts.join(' · ');
  }
}

class _GarmentTally {
  _GarmentTally(this.product);

  final Product product;
  int available = 0;
  int reserved = 0;
  int sold = 0;

  int get total => available + reserved + sold;
}

/// Prendas del lote que entran en [size] o en [category].
///
/// Usa las mismas reglas que [computeLotStats]: stock del lote, reservas
/// activas y ventas cerradas.
List<LotGarmentShare> garmentsForLotShare({
  required Lot lot,
  required List<Product> products,
  required List<DraftOrder> openOrders,
  required List<DraftOrder> closedOrders,
  String? size,
  String? category,
  bool countReservedAsSold = false,
}) {
  final bySize = size != null;
  final live = <String, Product>{};
  for (final product in products) {
    if (product.isDeleted) continue;
    live[product.id] = product;
  }

  final tallies = <String, _GarmentTally>{};

  void bump(Product product, void Function(_GarmentTally tally) apply) {
    apply(tallies.putIfAbsent(product.id, () => _GarmentTally(product)));
  }

  bool matchesSize(String raw) => !bySize || lotSizeLabel(raw) == size;
  bool matchesCategory(Product product) =>
      bySize || lotCategoryLabel(product) == category;

  for (final product in live.values) {
    if (bySize) {
      for (final variant in product.variants) {
        if (!matchesSize(variant.size)) continue;
        var sizeUnits = 0;
        for (final layer in product.layersOf(variant)) {
          if (layer.lotId == lot.id && layer.quantity > 0) {
            sizeUnits += layer.quantity;
          }
        }
        if (sizeUnits <= 0) continue;
        bump(product, (tally) => tally.available += sizeUnits);
      }
      continue;
    }
    if (!matchesCategory(product)) continue;
    final units = product.unitsInLot(lot.id);
    if (units <= 0) continue;
    bump(product, (tally) => tally.available += units);
  }

  for (final order in openOrders) {
    if (order.isDeleted || !order.isActive) continue;
    final linesByKey = {for (final line in order.lines) line.lineKey: line};
    for (final hold in order.stockReservations) {
      if (hold.quantity <= 0) continue;
      final product = live[hold.productId];
      if (product == null) continue;
      if (!matchesSize(hold.size)) continue;
      final line = linesByKey[hold.key];
      if (!matchesCategory(product)) continue;
      final units = unitsForLot(
        lotId: lot.id,
        hold: hold,
        line: line,
        product: product,
      );
      if (units <= 0) continue;
      bump(product, (tally) => tally.reserved += units);
    }
  }

  for (final order in closedOrders) {
    if (order.isDeleted || !order.isClosed) continue;
    final holdsByKey = {
      for (final hold in order.stockReservations) hold.key: hold,
    };
    for (final line in order.lines) {
      if (line.quantity <= 0) continue;
      final product = live[line.product.id];
      if (product == null) continue;
      if (!matchesSize(line.variant.size)) continue;
      if (!matchesCategory(product)) continue;
      final units = unitsForLot(
        lotId: lot.id,
        hold: holdsByKey[line.lineKey],
        line: line,
        product: product,
      );
      if (units <= 0) continue;
      bump(product, (tally) => tally.sold += units);
    }
  }

  if (countReservedAsSold) {
    for (final tally in tallies.values) {
      tally.sold += tally.reserved;
      tally.reserved = 0;
    }
  }

  final shares =
      [
        for (final tally in tallies.values)
          if (tally.total > 0)
            LotGarmentShare(
              product: tally.product,
              available: tally.available,
              reserved: tally.reserved,
              sold: tally.sold,
            ),
      ]..sort(
        (a, b) => a.product.name.toLowerCase().compareTo(
          b.product.name.toLowerCase(),
        ),
      );
  return shares;
}

double _remainingPercent(double cost, double recovered) {
  if (cost <= 0) return 0;
  final remaining = (cost - recovered) / cost * 100;
  if (remaining <= 0) return 0;
  if (remaining >= 100) return 100;
  return remaining;
}
