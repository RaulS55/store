import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/money.dart';
import '../../data/session_exception.dart';
import '../../data/session_store.dart';
import '../../models/company.dart';
import '../../models/lot.dart';
import '../../models/transport.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_confirm_dialog.dart';
import '../../widgets/app_snack_bar.dart';
import '../customers/customer_sheets.dart';
import '../settings/dollar_rate_sheet.dart';

Future<Transport?> showTransportForm(
  BuildContext context, {
  Transport? transport,
}) {
  return showWhiteSheet<Transport>(
    context: context,
    builder: (context) => _TransportFormSheet(transport: transport),
  );
}

Future<void> deleteTransportWithConfirm({
  required BuildContext context,
  required Transport transport,
}) async {
  final confirmed = await showAppConfirmDialog(
    context: context,
    title: 'Eliminar transporte',
    message:
        '¿Eliminar ${transport.displayName}? Los lotes quedan sin transporte y sin el gasto repartido.',
    confirmLabel: 'Eliminar',
  );
  if (!confirmed || !context.mounted) return;
  try {
    await context.read<AppStore>().deleteTransport(transport.id);
  } catch (error, stack) {
    debugPrint('Transport delete failed: $error');
    debugPrint('$stack');
    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      content: const Text('No se pudo eliminar el transporte.'),
    );
    return;
  }
  if (!context.mounted) return;
  AppSnackBar.show(context, content: const Text('Transporte eliminado'));
}

class _TransportFormSheet extends StatefulWidget {
  const _TransportFormSheet({this.transport});

  final Transport? transport;

  @override
  State<_TransportFormSheet> createState() => _TransportFormSheetState();
}

class _TransportFormSheetState extends State<_TransportFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _expenses;
  late DateTime _date;
  var _currency = MoneyCurrency.ars;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final transport = widget.transport;
    _name = TextEditingController(text: transport?.name ?? '');
    _currency = transport?.currency ?? MoneyCurrency.ars;
    _expenses = TextEditingController(
      text: transport == null ? '' : _moneyText(transport.expenses, _currency),
    );
    _expenses.addListener(_refresh);
    final today = DateTime.now();
    _date =
        transport?.calendarDate ?? DateTime(today.year, today.month, today.day);
  }

  @override
  void dispose() {
    _expenses.removeListener(_refresh);
    _name.dispose();
    _expenses.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  double? _parseMoney(String raw, MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) return parseDollarRate(raw);
    return MoneyFormat.parse(raw);
  }

  String _moneyText(double value, MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) return formatDecimalAmount(value);
    return MoneyFormat.grouped(value);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.transport != null;
    final canSave = _parseMoney(_expenses.text, _currency) != null && !_saving;
    return Material(
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Editar transporte' : 'Nuevo transporte',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'El gasto se reparte después entre los lotes asignados.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const ValueKey('transport-date'),
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(AppRadii.md),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Fecha',
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                child: Text(formatLotDay(_date)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('transport-name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre (opcional)',
                hintText: 'Ej. Envío marzo',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('transport-expenses'),
                    controller: _expenses,
                    keyboardType: _keyboard(_currency),
                    inputFormatters: _moneyInputs(_currency),
                    decoration: InputDecoration(
                      labelText: 'Gastos',
                      hintText: _currency == MoneyCurrency.usd
                          ? 'Ej. 15,50'
                          : 'Ej. 150.000',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const ValueKey('transport-expenses-currency'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(64, 48),
                    foregroundColor: AppColors.terracotta,
                  ),
                  onPressed: _saving ? null : _toggleCurrency,
                  child: Text(_currency == MoneyCurrency.usd ? 'USD' : 'ARS'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('save-transport'),
              onPressed: canSave ? _save : null,
              child: const Text('Guardar transporte'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
      helpText: 'Fecha del transporte',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    final expenses = _parseMoney(_expenses.text, _currency);
    if (expenses == null || expenses <= 0 || _saving) return;
    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final existing = widget.transport;
    try {
      final now = DateTime.now().toUtc();
      final transport = Transport(
        id: existing?.id ?? store.nextTransportId(),
        name: _name.text.trim(),
        expenses: expenses,
        currency: _currency,
        exchangeRate: _frozenRate(
          amount: expenses,
          currency: _currency,
          previousAmount: existing?.expenses,
          previousCurrency: existing?.currency,
          previousRate: existing?.exchangeRate,
        ),
        date: DateTime.utc(_date.year, _date.month, _date.day),
        split: existing?.split,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        deletedAt: existing?.deletedAt,
      );
      await store.upsertTransport(transport);
      if (!mounted) return;
      Navigator.pop(context, store.transportById(transport.id) ?? transport);
    } catch (error, stack) {
      debugPrint('Transport save failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.show(
        context,
        content: const Text('No se pudo guardar el transporte.'),
      );
    }
  }

  double? _frozenRate({
    required double amount,
    required MoneyCurrency currency,
    required double? previousAmount,
    required MoneyCurrency? previousCurrency,
    required double? previousRate,
  }) {
    if (amount <= 0) return null;
    final same =
        previousAmount != null &&
        (previousAmount - amount).abs() < 0.005 &&
        previousCurrency == currency;
    if (same) return previousRate;
    return context.read<AppStore>().dollarRate;
  }

  TextInputType _keyboard(MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) {
      return const TextInputType.numberWithOptions(decimal: true);
    }
    return TextInputType.number;
  }

  List<TextInputFormatter> _moneyInputs(MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) {
      return [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
    }
    return [MoneyFormat.inputFormatter];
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
    final current = _currency;
    final next = current == MoneyCurrency.usd
        ? MoneyCurrency.ars
        : MoneyCurrency.usd;
    final rate = await _rateForDollars();
    if (!mounted || rate == null) return;
    final parsed = _parseMoney(_expenses.text, current);
    setState(() {
      _currency = next;
      if (parsed != null) {
        final converted = MoneyQuote(
          amount: parsed,
          currency: current,
        ).amountIn(next, currentRate: rate);
        if (converted != null) {
          final text = _moneyText(converted, next);
          _expenses.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }
      }
    });
  }
}
