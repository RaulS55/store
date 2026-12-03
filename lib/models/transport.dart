import 'lot.dart';
import 'map_date.dart';
import 'map_value.dart';
import 'money.dart';
import 'sync_record.dart';

enum TransportSplit {
  equal,
  proportional;

  static TransportSplit? fromStorage(String? value) {
    for (final split in TransportSplit.values) {
      if (split.name == value) return split;
    }
    return null;
  }
}

class Transport {
  const Transport({
    required this.id,
    this.name = '',
    required this.expenses,
    this.currency = MoneyCurrency.ars,
    this.exchangeRate,
    this.date,
    this.split,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final double expenses;
  final MoneyCurrency currency;
  final double? exchangeRate;
  final DateTime? date;
  final TransportSplit? split;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get displayName {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return 'Transporte · $dateLabel';
  }

  DateTime get calendarDate {
    final source = date ?? createdAt.toUtc();
    return DateTime(source.year, source.month, source.day);
  }

  String get dateLabel => formatLotDay(calendarDate);

  MoneyQuote get expensesQuote => MoneyQuote(
    amount: expenses,
    currency: currency,
    frozenRate: exchangeRate,
  );

  double shownExpenses(MoneyCurrency view, {double? currentRate}) {
    return expensesQuote.amountIn(view, currentRate: currentRate) ?? expenses;
  }

  factory Transport.fromMap(String id, Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final record = SyncRecord.fromMap(id, data);
    return Transport(
      id: record.id,
      name: (data['name'] as String? ?? '').trim(),
      expenses: (data['expenses'] as num?)?.toDouble() ?? 0,
      currency: MoneyCurrency.fromStorage(data['currency'] as String?),
      exchangeRate: (data['exchangeRate'] as num?)?.toDouble(),
      date: parseOptionalMapDate(data['date']),
      split: TransportSplit.fromStorage(data['split'] as String?),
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
      'expenses': expenses,
      if (currency != MoneyCurrency.ars) 'currency': currency.name,
      if (exchangeRate != null) 'exchangeRate': exchangeRate,
      'date': date?.toUtc().toIso8601String(),
      if (split != null) 'split': split!.name,
    };
  }

  Transport copyWith({
    String? id,
    String? name,
    double? expenses,
    MoneyCurrency? currency,
    double? exchangeRate,
    DateTime? date,
    TransportSplit? split,
    bool clearSplit = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Transport(
      id: id ?? this.id,
      name: name ?? this.name,
      expenses: expenses ?? this.expenses,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      date: date ?? this.date,
      split: clearSplit ? null : (split ?? this.split),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
