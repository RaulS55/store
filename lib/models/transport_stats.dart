import 'lot.dart';
import 'lot_stats.dart';
import 'money.dart';
import 'transport.dart';

/// Cifras de un transporte: lo invertido en sus lotes, los gastos y lo vendido.
class TransportStats {
  const TransportStats({
    required this.lotCost,
    required this.expenses,
    required this.invested,
    required this.recovered,
    required this.reserved,
    required this.expected,
    required this.currentProfit,
    required this.expectedProfit,
    required this.recoveredPercent,
  });

  /// Suma del precio de compra de los lotes, sin los gastos de transporte.
  final double lotCost;

  /// Gastos cargados en el transporte.
  final double expenses;

  /// [lotCost] más [expenses].
  final double invested;

  /// Vendido en la app y por otro medio.
  final double recovered;

  final double reserved;
  final double expected;
  final double currentProfit;
  final double expectedProfit;

  /// Porcentaje de [invested] ya cubierto con [recovered].
  final double recoveredPercent;
}

TransportStats computeTransportStats({
  required Transport transport,
  required List<Lot> lots,
  required List<LotStats> lotStats,
  required MoneyCurrency view,
  double? currentRate,
}) {
  var lotCost = 0.0;
  for (final lot in lots) {
    if (lot.isDeleted) continue;
    lotCost += lot.shownCost(view, currentRate: currentRate);
  }
  final expenses = transport.shownExpenses(view, currentRate: currentRate);
  final invested = lotCost + expenses;
  var recovered = 0.0;
  var reserved = 0.0;
  var expected = 0.0;
  for (final stats in lotStats) {
    recovered += stats.soldValue;
    reserved += stats.reservedValue;
    expected += stats.expectedValue;
  }
  return TransportStats(
    lotCost: lotCost,
    expenses: expenses,
    invested: invested,
    recovered: recovered,
    reserved: reserved,
    expected: expected,
    currentProfit: recovered > invested ? recovered - invested : 0,
    expectedProfit: expected > invested ? expected - invested : 0,
    recoveredPercent: _coveredPercent(invested, recovered),
  );
}

double _coveredPercent(double invested, double recovered) {
  if (invested <= 0) return 0;
  final covered = recovered / invested * 100;
  if (covered <= 0) return 0;
  if (covered >= 100) return 100;
  return covered;
}
