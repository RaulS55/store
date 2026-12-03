import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/models/lot.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/models/transport.dart';
import 'package:store_app/models/transport_split.dart';

Lot _lot({
  required String id,
  required double cost,
  MoneyCurrency currency = MoneyCurrency.ars,
  double? rate,
}) {
  final stamp = DateTime.utc(2026, 3, 1);
  return Lot(
    id: id,
    cost: cost,
    costCurrency: currency,
    costExchangeRate: rate,
    createdAt: stamp,
    updatedAt: stamp,
  );
}

void main() {
  final stamp = DateTime.utc(2026, 3, 2, 12);

  test('Transport round trip keeps the date, expenses and split', () {
    final transport = Transport(
      id: 't1',
      name: ' Envío marzo ',
      expenses: 300,
      date: DateTime.utc(2026, 3, 2),
      split: TransportSplit.equal,
      createdAt: stamp,
      updatedAt: stamp,
    );
    final stored = Transport.fromMap(transport.id, transport.toMap());
    expect(stored.name, 'Envío marzo');
    expect(stored.displayName, 'Envío marzo');
    expect(stored.expenses, 300);
    expect(stored.dateLabel, '02/03/2026');
    expect(stored.split, TransportSplit.equal);
    expect(stored.toMap()['date'], '2026-03-02T00:00:00.000Z');
  });

  test('unnamed transport uses its date', () {
    final transport = Transport(
      id: 't1',
      expenses: 100,
      date: DateTime.utc(2026, 3, 2),
      createdAt: stamp,
      updatedAt: stamp,
    );
    expect(transport.displayName, 'Transporte · 02/03/2026');
  });

  test('old lot maps have no transport expense', () {
    final lot = Lot.fromMap('l1', {
      'id': 'l1',
      'cost': 100,
      'createdAt': stamp.toIso8601String(),
      'updatedAt': stamp.toIso8601String(),
    });
    expect(lot.transportId, isEmpty);
    expect(lot.transportExpense, 0);
    expect(lot.effectiveCost, 100);
  });

  test('equal split divides the expense and the last lot closes the sum', () {
    final lots = [
      _lot(id: 'a', cost: 10),
      _lot(id: 'b', cost: 20),
      _lot(id: 'c', cost: 30),
    ];
    final even = splitTransportExpenses(
      expenses: 300,
      currency: MoneyCurrency.ars,
      exchangeRate: null,
      split: TransportSplit.equal,
      lots: lots,
    );
    expect(even.applied, isTrue);
    expect(even.shares.map((share) => share.amount), [100, 100, 100]);

    final remainder = splitTransportExpenses(
      expenses: 100,
      currency: MoneyCurrency.ars,
      exchangeRate: null,
      split: TransportSplit.equal,
      lots: lots,
    );
    expect(remainder.shares.map((share) => share.amount), [
      33.33,
      33.33,
      33.34,
    ]);
    expect(
      remainder.shares.fold<double>(0, (sum, share) => sum + share.amount),
      100,
    );
  });

  test('proportional split follows each lot cost', () {
    final result = splitTransportExpenses(
      expenses: 400,
      currency: MoneyCurrency.ars,
      exchangeRate: null,
      split: TransportSplit.proportional,
      lots: [
        _lot(id: 'a', cost: 100),
        _lot(id: 'b', cost: 200),
        _lot(id: 'c', cost: 100),
      ],
    );
    expect(result.applied, isTrue);
    expect(result.shares.map((share) => share.amount), [100, 200, 100]);
  });

  test('proportional split does not apply when every cost is zero', () {
    final result = splitTransportExpenses(
      expenses: 400,
      currency: MoneyCurrency.ars,
      exchangeRate: null,
      split: TransportSplit.proportional,
      lots: [
        _lot(id: 'a', cost: 0),
        _lot(id: 'b', cost: 0),
      ],
    );
    expect(result.applied, isFalse);
    expect(result.shares, isEmpty);
  });

  test('a share is converted into the lot currency', () {
    final result = splitTransportExpenses(
      expenses: 1000,
      currency: MoneyCurrency.ars,
      exchangeRate: 1000,
      split: TransportSplit.equal,
      lots: [
        _lot(id: 'usd', cost: 10, currency: MoneyCurrency.usd, rate: 1000),
      ],
    );
    expect(result.applied, isTrue);
    expect(result.shares.single.amount, 1);
  });
}
