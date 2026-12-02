import 'lot.dart';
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

  String get label {
    final trimmed = size.trim();
    return trimmed.isEmpty ? 'Sin talle' : trimmed;
  }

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
    availableValue += product.sellingPrice * units;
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
      _tallyCategory(categoryCounts, line?.product ?? product).reserved +=
          units;
      final unitPrice = line?.unitPrice ?? product.sellingPrice;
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
      _tallyCategory(categoryCounts, line.product).sold += units;
      soldValue += line.unitPrice * units;
    }
  }

  final appSales = soldValue;
  final recovered = appSales + lot.soldElsewhere;
  final garmentValue = availableValue + reservedValue + appSales;
  final expectedValue = garmentValue + lot.soldElsewhere;
  final quantity = lot.quantity;
  final unitPrice = quantity != null && quantity > 0
      ? lot.derivedUnitCost
      : null;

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
    recoveryRemainingPercent: _remainingPercent(lot.cost, recovered),
    currentProfit: recovered > lot.cost ? recovered - lot.cost : 0,
    expectedProfit: expectedValue > lot.cost ? expectedValue - lot.cost : 0,
  );
}

_SizeTally _tally(Map<String, _SizeTally> counts, String size) {
  return counts.putIfAbsent(ApparelSizes.resolve(size), _SizeTally.new);
}

const _uncategorized = 'Sin categoría';

_SizeTally _tallyCategory(Map<String, _SizeTally> counts, Product product) {
  final label = product.categoryLabel.trim();
  return counts.putIfAbsent(
    label.isEmpty ? _uncategorized : label,
    _SizeTally.new,
  );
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
int unitsForLot({
  required String lotId,
  required StockReservation? hold,
  required OrderLine? line,
  required Product? product,
}) {
  final allocations = hold?.allocations ?? const <LotAllocation>[];
  if (allocations.any((allocation) => allocation.quantity > 0)) {
    var sum = 0;
    for (final allocation in allocations) {
      if (allocation.lotId == lotId && allocation.quantity > 0) {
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

double _remainingPercent(double cost, double recovered) {
  if (cost <= 0) return 0;
  final remaining = (cost - recovered) / cost * 100;
  if (remaining <= 0) return 0;
  if (remaining >= 100) return 100;
  return remaining;
}
