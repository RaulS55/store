import 'expense.dart';
import 'lot.dart';
import 'money.dart';
import 'order.dart';
import 'product.dart';

class CompanyStats {
  const CompanyStats({
    required this.garmentUnits,
    required this.availableUnits,
    required this.reservedUnits,
    required this.availableValue,
    required this.reservedValue,
    required this.reservedPaid,
    required this.reservedCustomerCredit,
    required this.reservedRemaining,
    required this.garmentValue,
    required this.soldUnits,
    required this.soldValue,
    required this.lotCost,
    required this.otherExpenses,
    required this.expectedGross,
    required this.expectedNet,
    required this.expectedNetAfterExpenses,
  });

  final int garmentUnits;
  final int availableUnits;
  final int reservedUnits;
  final double availableValue;
  final double reservedValue;
  final double reservedPaid;
  final double reservedCustomerCredit;
  final double reservedRemaining;
  final double garmentValue;
  final int soldUnits;
  final double soldValue;
  final double lotCost;
  final double otherExpenses;
  final double expectedGross;
  final double expectedNet;
  final double expectedNetAfterExpenses;
}

DateTime startOfLocalDay(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

DateTime endOfLocalDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59, 59, 999);
}

({DateTime from, DateTime to}) inclusiveLocalDayRange(
  DateTime start,
  DateTime end,
) {
  final from = startOfLocalDay(start);
  final to = endOfLocalDay(end);
  if (to.isBefore(from)) {
    return (from: startOfLocalDay(end), to: endOfLocalDay(start));
  }
  return (from: from, to: to);
}

({DateTime from, DateTime to}) currentMonthLocalRange([DateTime? now]) {
  final today = now ?? DateTime.now();
  return inclusiveLocalDayRange(DateTime(today.year, today.month, 1), today);
}

bool isWithinInclusiveRange(DateTime date, DateTime? from, DateTime? to) {
  if (from == null && to == null) return true;
  final value = date.toUtc();
  if (from != null && value.isBefore(from.toUtc())) return false;
  if (to != null && value.isAfter(to.toUtc())) return false;
  return true;
}

CompanyStats computeCompanyStats({
  required List<Product> products,
  required List<DraftOrder> openOrders,
  required List<DraftOrder> closedOrders,
  List<Lot> lots = const [],
  List<Expense> expenses = const [],
  DateTime? from,
  DateTime? to,
  MoneyCurrency view = MoneyCurrency.ars,
  double? currentRate,
  bool countReservedAsSold = false,
}) {
  final live = [
    for (final product in products)
      if (!product.isDeleted) product,
  ];
  final byId = {for (final product in live) product.id: product};

  final availableUnits = live.fold(0, (sum, product) => sum + product.stock);
  final availableValue = live.fold<double>(
    0,
    (sum, product) =>
        sum + _shown(product.sellingQuote, view, currentRate) * product.stock,
  );

  var reservedUnits = 0;
  var reservedValue = 0.0;
  var reservedPaid = 0.0;
  var reservedCustomerCredit = 0.0;
  var reservedRemaining = 0.0;
  for (final order in openOrders) {
    if (order.isDeleted || !order.isActive) continue;
    reservedPaid += order.shownPaid(view, currentRate: currentRate);
    var orderReserved = 0.0;
    final linesByKey = {for (final line in order.lines) line.lineKey: line};
    for (final hold in order.stockReservations) {
      final product = byId[hold.productId];
      if (product == null || hold.quantity <= 0) continue;
      reservedUnits += hold.quantity;
      final line = linesByKey[hold.key];
      final holdValue =
          (line == null
              ? _shown(product.sellingQuote, view, currentRate)
              : _lineUnit(line, view, currentRate)) *
          hold.quantity;
      reservedValue += holdValue;
      orderReserved += holdValue;
    }
    // A deposit can exceed this order's reserved clothes. That excess is
    // credit for the customer and does not reduce what other orders still owe.
    final gap = orderReserved - order.shownPaid(view, currentRate: currentRate);
    if (gap < 0) {
      reservedCustomerCredit += -gap;
    } else {
      reservedRemaining += gap;
    }
  }

  var soldUnits = 0;
  var soldValue = 0.0;
  var soldValueAllTime = 0.0;
  for (final order in closedOrders) {
    if (order.isDeleted || !order.isClosed) continue;
    for (final line in order.lines) {
      if (line.quantity <= 0) continue;
      soldValueAllTime += _lineUnit(line, view, currentRate) * line.quantity;
    }
    final soldAt = order.closedAt ?? order.createdAt;
    if (!isWithinInclusiveRange(soldAt, from, to)) continue;
    for (final line in order.lines) {
      if (line.quantity <= 0) continue;
      soldUnits += line.quantity;
      soldValue += _lineUnit(line, view, currentRate) * line.quantity;
    }
  }

  var lotCost = 0.0;
  var soldElsewhere = 0.0;
  for (final lot in lots) {
    if (lot.isDeleted) continue;
    lotCost += lot.shownEffectiveCost(view, currentRate: currentRate);
    soldElsewhere += lot.shownSoldElsewhere(view, currentRate: currentRate);
  }

  var otherExpenses = 0.0;
  for (final expense in expenses) {
    if (expense.isDeleted) continue;
    otherExpenses += expense.shownAmount(view, currentRate: currentRate);
  }

  final garmentUnits = availableUnits + reservedUnits;
  final garmentValue = availableValue + reservedValue;
  final expectedGross =
      availableValue + reservedValue + soldValueAllTime + soldElsewhere;
  final expectedNet = expectedGross - lotCost;

  var shownReservedUnits = reservedUnits;
  var shownReservedValue = reservedValue;
  var shownReservedPaid = reservedPaid;
  var shownReservedCustomerCredit = reservedCustomerCredit;
  var shownReservedRemaining = reservedRemaining;
  var shownSoldUnits = soldUnits;
  var shownSoldValue = soldValue;
  if (countReservedAsSold) {
    shownSoldUnits += reservedUnits;
    shownSoldValue += reservedValue;
    shownReservedUnits = 0;
    shownReservedValue = 0;
    shownReservedPaid = 0;
    shownReservedCustomerCredit = 0;
    shownReservedRemaining = 0;
  }

  return CompanyStats(
    garmentUnits: garmentUnits,
    availableUnits: availableUnits,
    reservedUnits: shownReservedUnits,
    availableValue: availableValue,
    reservedValue: shownReservedValue,
    reservedPaid: shownReservedPaid,
    reservedCustomerCredit: shownReservedCustomerCredit,
    reservedRemaining: shownReservedRemaining,
    garmentValue: garmentValue,
    soldUnits: shownSoldUnits,
    soldValue: shownSoldValue,
    lotCost: lotCost,
    otherExpenses: otherExpenses,
    expectedGross: expectedGross,
    expectedNet: expectedNet,
    expectedNetAfterExpenses: expectedNet - otherExpenses,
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
