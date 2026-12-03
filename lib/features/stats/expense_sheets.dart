import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/money.dart';
import '../../data/session_exception.dart';
import '../../data/session_store.dart';
import '../../models/company.dart';
import '../../models/expense.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_confirm_dialog.dart';
import '../../widgets/app_snack_bar.dart';
import '../customers/customer_sheets.dart';
import '../settings/dollar_rate_sheet.dart';

Future<Expense?> showExpenseForm(BuildContext context, {Expense? expense}) {
  return showWhiteSheet<Expense>(
    context: context,
    builder: (context) => _ExpenseFormSheet(expense: expense),
  );
}

Future<void> deleteExpenseWithConfirm({
  required BuildContext context,
  required Expense expense,
}) async {
  final confirmed = await showAppConfirmDialog(
    context: context,
    title: 'Eliminar gasto',
    message: '¿Eliminar ${expense.displayName}?',
    confirmLabel: 'Eliminar',
  );
  if (!confirmed || !context.mounted) return;
  try {
    await context.read<AppStore>().deleteExpense(expense.id);
  } catch (error, stack) {
    debugPrint('Expense delete failed: $error');
    debugPrint('$stack');
    if (!context.mounted) return;
    AppSnackBar.show(context, content: Text('No se pudo eliminar el gasto.'));
    return;
  }
  if (!context.mounted) return;
  AppSnackBar.show(context, content: Text('Gasto eliminado'));
}

class _ExpenseFormSheet extends StatefulWidget {
  const _ExpenseFormSheet({this.expense});

  final Expense? expense;

  @override
  State<_ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends State<_ExpenseFormSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  var _currency = MoneyCurrency.ars;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _currency = expense?.currency ?? MoneyCurrency.ars;
    _amount = TextEditingController(
      text: expense == null ? '' : _moneyText(expense.amount, _currency),
    );
    _note = TextEditingController(text: expense?.note ?? '');
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double? _parse(String raw) {
    if (_currency == MoneyCurrency.usd) return parseDollarRate(raw);
    return MoneyFormat.parse(raw);
  }

  String _moneyText(double value, MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) return formatDecimalAmount(value);
    return MoneyFormat.grouped(value);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.expense != null;
    final canSave = _parse(_amount.text) != null && !_saving;
    return ColoredBox(
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Editar gasto' : 'Nuevo gasto',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Viajes, sueldos y similares. El monto entra en otros gastos.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('expense-amount'),
                    controller: _amount,
                    keyboardType: _currency == MoneyCurrency.usd
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.number,
                    inputFormatters: [
                      _currency == MoneyCurrency.usd
                          ? FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            )
                          : MoneyFormat.inputFormatter,
                    ],
                    decoration: InputDecoration(
                      labelText: 'Monto',
                      hintText: _currency == MoneyCurrency.usd
                          ? 'Ej. 15,50'
                          : 'Ej. 50.000',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const ValueKey('expense-currency'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(64, 48),
                    foregroundColor: AppColors.terracotta,
                  ),
                  onPressed: _saving ? null : () => _toggleCurrency(),
                  child: Text(_currency == MoneyCurrency.usd ? 'USD' : 'ARS'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('expense-note'),
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nota (opcional)',
                hintText: 'Ej. Viaje o sueldo',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('save-expense'),
              onPressed: canSave ? _save : null,
              child: const Text('Guardar gasto'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final amount = _parse(_amount.text);
    if (amount == null || amount <= 0 || _saving) return;
    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final existing = widget.expense;
    final same =
        existing != null &&
        (existing.amount - amount).abs() < 0.005 &&
        existing.currency == _currency;
    try {
      final now = DateTime.now().toUtc();
      final expense = Expense(
        id: existing?.id ?? store.nextExpenseId(),
        amount: amount,
        note: _note.text.trim(),
        currency: _currency,
        exchangeRate: same ? existing.exchangeRate : store.dollarRate,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        deletedAt: existing?.deletedAt,
      );
      await store.upsertExpense(expense);
      if (!mounted) return;
      Navigator.pop(context, store.expenseById(expense.id) ?? expense);
    } catch (error, stack) {
      debugPrint('Expense save failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.show(context, content: Text('No se pudo guardar el gasto.'));
    }
  }

  Future<double?> _rateForDollars() async {
    final store = context.read<AppStore>();
    SessionStore? session;
    try {
      session = context.read<SessionStore>();
    } on ProviderNotFoundException {
      session = null;
    }
    final stored = normalizeDollarRate(
      session?.company?.dollarRate ?? store.dollarRate,
    );
    if (stored != null) return stored;
    if (session != null && !session.canEditCompanySettings) {
      AppSnackBar.show(
        context,
        content: const Text('Cargá el valor del dólar en configuración.'),
      );
      return null;
    }
    final entered = await showDollarRateSheet(context);
    if (!mounted || entered == null) return null;
    final show =
        session?.company?.showPricesInDollars ?? store.showPricesInDollars;
    try {
      if (session != null) {
        await session.setCompanyDollar(
          dollarRate: entered,
          showPricesInDollars: show,
        );
      }
    } on SessionException catch (error) {
      if (!mounted) return null;
      AppSnackBar.show(context, content: Text(error.message));
      return null;
    }
    if (!mounted) return null;
    context.read<AppStore>().applyDollarSettings(
      dollarRate: entered,
      showPricesInDollars: show,
    );
    return entered;
  }

  Future<void> _toggleCurrency() async {
    final from = _currency;
    final next = from == MoneyCurrency.usd
        ? MoneyCurrency.ars
        : MoneyCurrency.usd;
    final rate = await _rateForDollars();
    if (!mounted || rate == null) return;
    final parsed = _parse(_amount.text);
    setState(() {
      _currency = next;
      if (parsed == null) return;
      final converted = MoneyQuote(
        amount: parsed,
        currency: from,
      ).amountIn(next, currentRate: rate);
      if (converted != null) _amount.text = _moneyText(converted, next);
    });
  }
}
