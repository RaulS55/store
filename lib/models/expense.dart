import 'map_value.dart';
import 'money.dart';
import 'sync_record.dart';

class Expense {
  const Expense({
    required this.id,
    required this.amount,
    this.note = '',
    this.currency = MoneyCurrency.ars,
    this.exchangeRate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final double amount;
  final String note;
  final MoneyCurrency currency;
  final double? exchangeRate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get displayName {
    final trimmed = note.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return 'Otro gasto';
  }

  MoneyQuote get quote =>
      MoneyQuote(amount: amount, currency: currency, frozenRate: exchangeRate);

  double shownAmount(MoneyCurrency view, {double? currentRate}) {
    return quote.amountIn(view, currentRate: currentRate) ?? amount;
  }

  factory Expense.fromMap(String id, Map<String, dynamic> map) {
    final data = coerceStringKeyMap(map);
    final record = SyncRecord.fromMap(id, data);
    return Expense(
      id: record.id,
      amount: (data['amount'] as num?)?.toDouble() ?? 0,
      note: (data['note'] as String? ?? '').trim(),
      currency: MoneyCurrency.fromStorage(data['currency'] as String?),
      exchangeRate: (data['exchangeRate'] as num?)?.toDouble(),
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
      'amount': amount,
      'note': note.trim(),
      if (currency != MoneyCurrency.ars) 'currency': currency.name,
      if (exchangeRate != null) 'exchangeRate': exchangeRate,
    };
  }

  Expense copyWith({
    String? id,
    double? amount,
    String? note,
    MoneyCurrency? currency,
    double? exchangeRate,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Expense(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      note: note ?? this.note,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}
