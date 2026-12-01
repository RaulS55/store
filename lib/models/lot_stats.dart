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
    required this.unitPrice,
    required this.soldValue,
    required this.reservedValue,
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
  final double? unitPrice;
  final double soldValue;
  final double reservedValue;
  final double garmentValue;
  final double expectedValue;
  final double recoveryRemainingPercent;
  final double currentProfit;
  final double expectedProfit;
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
  var availableUnits = 0;
  var availableValue = 0.0;
  for (final product in live.values) {
    final units = product.unitsInLot(lot.id);
    if (units <= 0) continue;
    availableUnits += units;
    availableValue += product.sellingPrice * units;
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
    unitPrice: unitPrice,
    soldValue: recovered,
    reservedValue: reservedValue,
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
