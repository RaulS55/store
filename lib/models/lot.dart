import 'map_date.dart';
import 'map_value.dart';
import 'money.dart';
import 'sync_record.dart';

String formatLotDay(DateTime value) {
  final dd = value.day.toString().padLeft(2, '0');
  final mm = value.month.toString().padLeft(2, '0');
  return '$dd/$mm/${value.year}';
}

class Lot {
  const Lot({
    required this.id,
    this.name = '',
    required this.cost,
    this.quantity,
    this.weightKg,
    this.unitCost,
    this.soldElsewhere = 0,
    this.costCurrency = MoneyCurrency.ars,
    this.costExchangeRate,
    this.soldElsewhereCurrency = MoneyCurrency.ars,
    this.soldElsewhereExchangeRate,
    this.date,
    this.transportId = '',
    this.transportExpense = 0,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final double cost;
  final int? quantity;
  final double? weightKg;
  final double? unitCost;
  final double soldElsewhere;
  final MoneyCurrency costCurrency;
  final double? costExchangeRate;
  final MoneyCurrency soldElsewhereCurrency;
  final double? soldElsewhereExchangeRate;
  final DateTime? date;
  final String transportId;
  final double transportExpense;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  bool get byWeight {
    final kilos = weightKg;
    return kilos != null && kilos > 0;
  }

  String get displayName {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return 'Lote · $dateLabel';
  }

  DateTime get calendarDate {
    final source = date ?? createdAt.toUtc();
    return DateTime(source.year, source.month, source.day);
  }

  String get dateLabel => formatLotDay(calendarDate);

  double? get derivedUnitCost {
    if (byWeight) return cost / weightKg!;
    if (unitCost != null) return unitCost;
    final qty = quantity;
    if (qty == null || qty <= 0) return null;
    return cost / qty;
  }

  MoneyQuote get costQuote => MoneyQuote(
    amount: cost,
    currency: costCurrency,
    frozenRate: costExchangeRate,
  );

  MoneyQuote get soldElsewhereQuote => MoneyQuote(
    amount: soldElsewhere,
    currency: soldElsewhereCurrency,
    frozenRate: soldElsewhereExchangeRate,
  );

  double shownCost(MoneyCurrency view, {double? currentRate}) {
    return costQuote.amountIn(view, currentRate: currentRate) ?? cost;
  }

  double shownSoldElsewhere(MoneyCurrency view, {double? currentRate}) {
    if (soldElsewhere <= 0) return 0;
    return soldElsewhereQuote.amountIn(view, currentRate: currentRate) ??
        soldElsewhere;
  }

  double? shownUnitCost(MoneyCurrency view, {double? currentRate}) {
    final unit = derivedUnitCost;
    if (unit == null) return null;
    return MoneyQuote(
          amount: unit,
          currency: costCurrency,
          frozenRate: costExchangeRate,
        ).amountIn(view, currentRate: currentRate) ??
        unit;
  }

  /// Precio de compra más el gasto de transporte, en la moneda del lote.
  double get effectiveCost =>
      cost + (transportExpense > 0 ? transportExpense : 0);

  /// Unitario de compra. Con gasto de transporte, sale de la suma.
  double? get effectiveUnitCost {
    if (transportExpense <= 0) return derivedUnitCost;
    if (byWeight) return effectiveCost / weightKg!;
    final qty = quantity;
    if (qty == null || qty <= 0) return null;
    return effectiveCost / qty;
  }

  double shownTransportExpense(MoneyCurrency view, {double? currentRate}) {
    if (transportExpense <= 0) return 0;
    return MoneyQuote(
          amount: transportExpense,
          currency: costCurrency,
          frozenRate: costExchangeRate,
        ).amountIn(view, currentRate: currentRate) ??
        transportExpense;
  }

  double shownEffectiveCost(MoneyCurrency view, {double? currentRate}) {
    return shownCost(view, currentRate: currentRate) +
        shownTransportExpense(view, currentRate: currentRate);
  }

  double? shownEffectiveUnitCost(MoneyCurrency view, {double? currentRate}) {
    final unit = effectiveUnitCost;
    if (unit == null) return null;
    return MoneyQuote(
          amount: unit,
          currency: costCurrency,
          frozenRate: costExchangeRate,
        ).amountIn(view, currentRate: currentRate) ??
        unit;
  }

  factory Lot.fromMap(String id, Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final record = SyncRecord.fromMap(id, data);
    final rawQuantity = data['quantity'] as num?;
    final parsedQuantity = rawQuantity?.toInt();
    final rawWeight = (data['weightKg'] as num?)?.toDouble();
    final weightKg = rawWeight == null || !rawWeight.isFinite || rawWeight <= 0
        ? null
        : rawWeight;
    final quantity = weightKg != null
        ? null
        : parsedQuantity == null || parsedQuantity <= 0
        ? null
        : parsedQuantity;
    return Lot(
      id: record.id,
      name: (data['name'] as String? ?? '').trim(),
      cost: (data['cost'] as num?)?.toDouble() ?? 0,
      quantity: quantity,
      weightKg: weightKg,
      unitCost: (data['unitCost'] as num?)?.toDouble(),
      soldElsewhere: (data['soldElsewhere'] as num?)?.toDouble() ?? 0,
      costCurrency: MoneyCurrency.fromStorage(data['costCurrency'] as String?),
      costExchangeRate: (data['costExchangeRate'] as num?)?.toDouble(),
      soldElsewhereCurrency: MoneyCurrency.fromStorage(
        data['soldElsewhereCurrency'] as String?,
      ),
      soldElsewhereExchangeRate: (data['soldElsewhereExchangeRate'] as num?)
          ?.toDouble(),
      date: parseOptionalMapDate(data['date']),
      transportId: (data['transportId'] as String? ?? '').trim(),
      transportExpense: (data['transportExpense'] as num?)?.toDouble() ?? 0,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      deletedAt: record.deletedAt,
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
      'name': name.trim(),
      'cost': cost,
      'quantity': byWeight ? null : quantity,
      if (byWeight) 'weightKg': weightKg,
      'unitCost': unitCost,
      'soldElsewhere': soldElsewhere,
      if (costCurrency != MoneyCurrency.ars) 'costCurrency': costCurrency.name,
      if (costExchangeRate != null) 'costExchangeRate': costExchangeRate,
      if (soldElsewhereCurrency != MoneyCurrency.ars)
        'soldElsewhereCurrency': soldElsewhereCurrency.name,
      if (soldElsewhereExchangeRate != null)
        'soldElsewhereExchangeRate': soldElsewhereExchangeRate,
      'date': date?.toUtc().toIso8601String(),
      'transportId': transportId.trim(),
      'transportExpense': transportExpense,
    };
  }

  Lot copyWith({
    String? id,
    String? name,
    double? cost,
    int? quantity,
    double? weightKg,
    double? unitCost,
    double? soldElsewhere,
    MoneyCurrency? costCurrency,
    double? costExchangeRate,
    MoneyCurrency? soldElsewhereCurrency,
    double? soldElsewhereExchangeRate,
    DateTime? date,
    String? transportId,
    double? transportExpense,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Lot(
      id: id ?? this.id,
      name: name ?? this.name,
      cost: cost ?? this.cost,
      quantity: quantity ?? this.quantity,
      weightKg: weightKg ?? this.weightKg,
      unitCost: unitCost ?? this.unitCost,
      soldElsewhere: soldElsewhere ?? this.soldElsewhere,
      costCurrency: costCurrency ?? this.costCurrency,
      costExchangeRate: costExchangeRate ?? this.costExchangeRate,
      soldElsewhereCurrency:
          soldElsewhereCurrency ?? this.soldElsewhereCurrency,
      soldElsewhereExchangeRate:
          soldElsewhereExchangeRate ?? this.soldElsewhereExchangeRate,
      date: date ?? this.date,
      transportId: transportId ?? this.transportId,
      transportExpense: transportExpense ?? this.transportExpense,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
