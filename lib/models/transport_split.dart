import 'lot.dart';
import 'money.dart';
import 'transport.dart';

class TransportShare {
  const TransportShare({required this.lotId, required this.amount});

  final String lotId;

  /// Parte del gasto, en la moneda del costo del lote.
  final double amount;
}

class TransportSplitResult {
  const TransportSplitResult({required this.applied, required this.shares});

  final bool applied;
  final List<TransportShare> shares;

  static const skipped = TransportSplitResult(applied: false, shares: []);
}

/// Reparte [expenses] entre [lots]. El último lote cierra la suma.
///
/// El modo proporcional usa el precio de compra, sin el gasto ya cargado.
/// Si esos costos suman 0, el resultado no se aplica.
TransportSplitResult splitTransportExpenses({
  required double expenses,
  required MoneyCurrency currency,
  required double? exchangeRate,
  required TransportSplit? split,
  required List<Lot> lots,
  double? currentRate,
}) {
  if (split == null || !expenses.isFinite || expenses < 0) {
    return TransportSplitResult.skipped;
  }
  final members = [
    for (final lot in lots)
      if (!lot.isDeleted) lot,
  ];
  if (members.isEmpty) {
    return const TransportSplitResult(applied: true, shares: []);
  }

  final total = _cents(expenses);
  final List<double> parts;
  if (split == TransportSplit.equal) {
    parts = _equalParts(total, members.length);
  } else {
    final weights = [
      for (final lot in members)
        lot.shownCost(currency, currentRate: currentRate ?? exchangeRate),
    ];
    final weightSum = weights.fold<double>(0, (sum, weight) => sum + weight);
    if (weightSum <= 0) return TransportSplitResult.skipped;
    parts = _weightedParts(total, weights);
  }

  final shares = <TransportShare>[];
  for (var i = 0; i < members.length; i++) {
    final converted = _toLotCurrency(
      amount: parts[i],
      from: currency,
      rate: exchangeRate,
      lot: members[i],
      currentRate: currentRate,
    );
    if (converted == null) return TransportSplitResult.skipped;
    shares.add(TransportShare(lotId: members[i].id, amount: converted));
  }
  return TransportSplitResult(applied: true, shares: shares);
}

double _cents(double value) => (value * 100).round() / 100;

List<double> _equalParts(double total, int count) {
  final each = _cents(total / count);
  final parts = List<double>.filled(count, each);
  final used = _cents(each * (count - 1));
  parts[count - 1] = _cents(total - used);
  return parts;
}

List<double> _weightedParts(double total, List<double> weights) {
  final sum = weights.fold<double>(
    0,
    (totalWeight, weight) => totalWeight + weight,
  );
  final parts = <double>[];
  var used = 0.0;
  for (var i = 0; i < weights.length; i++) {
    if (i == weights.length - 1) {
      parts.add(_cents(total - used));
    } else {
      final part = _cents(total * weights[i] / sum);
      parts.add(part);
      used = _cents(used + part);
    }
  }
  return parts;
}

double? _toLotCurrency({
  required double amount,
  required MoneyCurrency from,
  required double? rate,
  required Lot lot,
  required double? currentRate,
}) {
  if (from == lot.costCurrency) return _cents(amount);
  return MoneyQuote(
    amount: amount,
    currency: from,
    frozenRate: rate ?? lot.costExchangeRate,
  ).amountIn(lot.costCurrency, currentRate: currentRate);
}
