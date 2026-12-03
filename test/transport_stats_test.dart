import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/models/lot.dart';
import 'package:store_app/models/lot_stats.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/models/transport.dart';
import 'package:store_app/models/transport_stats.dart';

void main() {
  final stamp = DateTime.utc(2026, 3, 2);

  test(
    'transport stats add lot cost, expenses and what is already recovered',
    () {
      final transport = Transport(
        id: 't1',
        expenses: 8000,
        createdAt: stamp,
        updatedAt: stamp,
      );
      final lots = [_lot('a', 10000), _lot('b', 30000)];
      final stats = computeTransportStats(
        transport: transport,
        lots: lots,
        lotStats: [
          _lotStats(sold: 12000, reserved: 3000, expected: 40000),
          _lotStats(sold: 0, reserved: 0, expected: 20000),
        ],
        view: MoneyCurrency.ars,
      );

      expect(stats.lotCost, 40000);
      expect(stats.expenses, 8000);
      expect(stats.invested, 48000);
      expect(stats.recovered, 12000);
      expect(stats.reserved, 3000);
      expect(stats.expected, 60000);
      expect(stats.currentProfit, 0);
      expect(stats.expectedProfit, 12000);
      expect(stats.recoveredPercent, 25);
    },
  );

  test('recovery percent stays at 100 when sales pass the total', () {
    final transport = Transport(
      id: 't1',
      expenses: 1000,
      createdAt: stamp,
      updatedAt: stamp,
    );
    final stats = computeTransportStats(
      transport: transport,
      lots: [_lot('a', 1000)],
      lotStats: [_lotStats(sold: 5000, expected: 5000)],
      view: MoneyCurrency.ars,
    );
    expect(stats.invested, 2000);
    expect(stats.currentProfit, 3000);
    expect(stats.recoveredPercent, 100);
  });
}

Lot _lot(String id, double cost) {
  final stamp = DateTime.utc(2026, 3, 2);
  return Lot(id: id, cost: cost, createdAt: stamp, updatedAt: stamp);
}

LotStats _lotStats({
  required double sold,
  required double expected,
  double reserved = 0,
}) {
  return LotStats(
    garmentUnits: 0,
    availableUnits: 0,
    reservedUnits: 0,
    soldUnits: 0,
    sizes: const [],
    categories: const [],
    unitPrice: null,
    soldValue: sold,
    reservedValue: reserved,
    availableValue: 0,
    garmentValue: expected,
    expectedValue: expected,
    recoveryRemainingPercent: 100,
    currentProfit: 0,
    expectedProfit: 0,
  );
}
