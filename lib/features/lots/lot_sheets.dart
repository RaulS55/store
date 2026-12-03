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
import '../../models/product.dart';
import '../../models/transport.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_snack_bar.dart';
import '../customers/customer_sheets.dart';
import '../settings/dollar_rate_sheet.dart';
import '../transports/transport_sheets.dart';

Future<Lot?> showLotForm(
  BuildContext context, {
  Lot? lot,
  bool byWeight = false,
  bool lockMeasure = false,
}) {
  return showWhiteSheet<Lot>(
    context: context,
    builder: (context) =>
        _LotFormSheet(lot: lot, byWeight: byWeight, lockMeasure: lockMeasure),
  );
}

class _LotFormSheet extends StatefulWidget {
  const _LotFormSheet({
    this.lot,
    this.byWeight = false,
    this.lockMeasure = false,
  });

  final Lot? lot;
  final bool byWeight;
  final bool lockMeasure;

  @override
  State<_LotFormSheet> createState() => _LotFormSheetState();
}

enum _LotMeasure { units, weight }

class _LotFormSheetState extends State<_LotFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _cost;
  late final TextEditingController _quantity;
  late final TextEditingController _weight;
  late final TextEditingController _unitCost;
  late final TextEditingController _soldElsewhere;
  late DateTime _date;
  late _LotMeasure _measure;
  var _transportId = '';
  var _transportQuery = '';
  var _transportPickerVersion = 0;
  var _transportReady = false;
  String? _transportError;
  var _costCurrency = MoneyCurrency.ars;
  var _soldCurrency = MoneyCurrency.ars;
  var _saving = false;
  var _syncing = false;

  @override
  void initState() {
    super.initState();
    final lot = widget.lot;
    _name = TextEditingController(text: lot?.name ?? '');
    _costCurrency = lot?.costCurrency ?? MoneyCurrency.ars;
    _soldCurrency = lot?.soldElsewhereCurrency ?? MoneyCurrency.ars;
    _cost = TextEditingController(
      text: lot == null ? '' : _moneyText(lot.cost, _costCurrency),
    );
    _quantity = TextEditingController(
      text: lot?.quantity == null ? '' : '${lot!.quantity}',
    );
    _weight = TextEditingController(
      text: lot != null && lot.byWeight ? KiloFormat.of(lot.weightKg!) : '',
    );
    final startsByWeight = lot?.byWeight ?? widget.byWeight;
    _measure = startsByWeight ? _LotMeasure.weight : _LotMeasure.units;
    _unitCost = TextEditingController(
      text: lot?.byWeight == true
          ? _kiloPriceFrom(lot?.cost, lot?.weightKg)
          : _unitFrom(lot?.cost, lot?.quantity),
    );
    _soldElsewhere = TextEditingController(
      text: lot == null || lot.soldElsewhere <= 0
          ? ''
          : _moneyText(lot.soldElsewhere, _soldCurrency),
    );
    final today = DateTime.now();
    _date = lot?.calendarDate ?? DateTime(today.year, today.month, today.day);
    _cost.addListener(_recalculateUnit);
    _quantity.addListener(_recalculateUnit);
    _weight.addListener(_recalculateUnit);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_transportReady) return;
    _transportReady = true;
    final id = widget.lot?.transportId ?? '';
    _transportId = id;
    final transport = context.read<AppStore>().transportById(id);
    _transportQuery = transport?.displayName ?? '';
  }

  @override
  void dispose() {
    _cost.removeListener(_recalculateUnit);
    _quantity.removeListener(_recalculateUnit);
    _weight.removeListener(_recalculateUnit);
    _name.dispose();
    _cost.dispose();
    _quantity.dispose();
    _weight.dispose();
    _unitCost.dispose();
    _soldElsewhere.dispose();
    super.dispose();
  }

  double? _parseMoney(String raw, MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) return parseDollarRate(raw);
    return MoneyFormat.parse(raw);
  }

  String _moneyText(double value, MoneyCurrency currency) {
    if (currency == MoneyCurrency.usd) return formatDecimalAmount(value);
    return MoneyFormat.grouped(value);
  }

  String _unitFrom(double? cost, int? quantity) {
    if (cost == null || quantity == null || quantity <= 0) return '';
    return _moneyText(cost / quantity, _costCurrency);
  }

  String _kiloPriceFrom(double? cost, double? kilos) {
    if (cost == null || kilos == null || kilos <= 0) return '';
    return _moneyText(cost / kilos, _costCurrency);
  }

  bool _measureLocked(AppStore store) {
    final lot = widget.lot;
    if (lot == null) return false;
    final id = lot.id;
    return store.products.any(
      (Product product) =>
          !product.isDeleted &&
          (product.lotId.trim() == id || product.unitsInLot(id) > 0),
    );
  }

  void _setText(TextEditingController controller, String value) {
    _syncing = true;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _syncing = false;
  }

  void _recalculateUnit() {
    if (_syncing) return;
    setState(() {});
    final cost = _parseMoney(_cost.text, _costCurrency);
    final parsedQty = int.tryParse(_quantity.text.trim());
    final next = _measure == _LotMeasure.weight
        ? _kiloPriceFrom(cost, KiloFormat.parse(_weight.text))
        : _unitFrom(
            cost,
            parsedQty != null && parsedQty > 0 ? parsedQty : null,
          );
    if (_unitCost.text != next) _setText(_unitCost, next);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.lot != null;
    final byWeight = _measure == _LotMeasure.weight;
    final measureReady = !byWeight || KiloFormat.parse(_weight.text) != null;
    final canSave =
        _parseMoney(_cost.text, _costCurrency) != null &&
        measureReady &&
        !_saving;
    final usedByProducts = _measureLocked(context.watch<AppStore>());
    final locked = usedByProducts || widget.lockMeasure;
    return ColoredBox(
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Editar lote' : 'Nuevo lote',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              byWeight
                  ? 'El precio de lote es obligatorio. El precio por kilo se calcula solo.'
                  : 'El precio de lote es obligatorio. El precio unitario se calcula solo.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
            ),
            const SizedBox(height: 16),
            SegmentedButton<_LotMeasure>(
              key: const ValueKey('lot-measure'),
              segments: const [
                ButtonSegment(
                  value: _LotMeasure.units,
                  label: Text('Por unidades'),
                ),
                ButtonSegment(
                  value: _LotMeasure.weight,
                  label: Text('Por kilo'),
                ),
              ],
              selected: {_measure},
              onSelectionChanged: locked
                  ? null
                  : (selection) {
                      setState(() => _measure = selection.first);
                      _recalculateUnit();
                    },
            ),
            if (locked) ...[
              const SizedBox(height: 8),
              Text(
                usedByProducts
                    ? 'Este lote ya tiene prendas. El modo no se puede cambiar.'
                    : 'El modo queda igual al de la prenda.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
              ),
            ],
            const SizedBox(height: 16),
            InkWell(
              key: const ValueKey('lot-date'),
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
              key: const ValueKey('lot-name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre (opcional)',
                hintText: 'Ej. Lote feria marzo',
              ),
            ),
            const SizedBox(height: 12),
            _transportField(context),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('lot-cost'),
                    controller: _cost,
                    keyboardType: _keyboard(_costCurrency),
                    inputFormatters: _moneyInputs(_costCurrency),
                    decoration: InputDecoration(
                      labelText: 'Precio de lote',
                      hintText: _moneyHint(_costCurrency),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _CurrencyButton(
                  fieldKey: const ValueKey('lot-cost-currency'),
                  currency: _costCurrency,
                  onPressed: _saving
                      ? null
                      : () => _toggleCurrency(costField: true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (byWeight)
              TextField(
                key: const ValueKey('lot-weight'),
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [KiloFormat.inputFormatter],
                decoration: const InputDecoration(
                  labelText: 'Kilos',
                  hintText: 'Ej. 12,5',
                ),
              )
            else
              TextField(
                key: const ValueKey('lot-quantity'),
                controller: _quantity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Cantidad (opcional)',
                  hintText: 'Unidades del lote',
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('lot-unit-cost'),
              controller: _unitCost,
              readOnly: true,
              enableInteractiveSelection: false,
              decoration: InputDecoration(
                labelText: byWeight ? 'Precio por kilo' : 'Precio unitario',
                hintText: byWeight
                    ? 'Precio de lote / kilos'
                    : 'Precio de lote / cantidad',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('lot-sold-elsewhere'),
                    controller: _soldElsewhere,
                    keyboardType: _keyboard(_soldCurrency),
                    inputFormatters: _moneyInputs(_soldCurrency),
                    decoration: InputDecoration(
                      labelText: 'Vendido por otro medio (opcional)',
                      hintText: _soldCurrency == MoneyCurrency.usd
                          ? 'Ej. 15,50'
                          : 'Plata ya cobrada afuera',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _CurrencyButton(
                  fieldKey: const ValueKey('lot-sold-elsewhere-currency'),
                  currency: _soldCurrency,
                  onPressed: _saving
                      ? null
                      : () => _toggleCurrency(costField: false),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('save-lot'),
              onPressed: canSave ? _save : null,
              child: const Text('Guardar lote'),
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
      helpText: 'Fecha del lote',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    final cost = _parseMoney(_cost.text, _costCurrency);
    if (cost == null || cost <= 0 || _saving) return;
    setState(() => _saving = true);
    final store = context.read<AppStore>();
    final existing = widget.lot;
    final byWeight = _measure == _LotMeasure.weight;
    final kilos = byWeight ? KiloFormat.parse(_weight.text) : null;
    if (byWeight && kilos == null) return;
    final qty = int.tryParse(_quantity.text.trim());
    final quantity = byWeight || qty == null || qty <= 0 ? null : qty;
    final unit = byWeight
        ? cost / kilos!
        : quantity == null
        ? null
        : cost / quantity;
    final sold = _parseMoney(_soldElsewhere.text, _soldCurrency) ?? 0;
    final transport = _chosenTransport(store);
    if (_transportQuery.trim().isNotEmpty && transport == null) {
      setState(() {
        _saving = false;
        _transportError = 'Elegí un transporte de la lista';
      });
      return;
    }
    try {
      final now = DateTime.now().toUtc();
      final lot = Lot(
        id: existing?.id ?? store.nextLotId(),
        name: _name.text.trim(),
        cost: cost,
        costCurrency: _costCurrency,
        costExchangeRate: _frozenRate(
          amount: cost,
          currency: _costCurrency,
          previousAmount: existing?.cost,
          previousCurrency: existing?.costCurrency,
          previousRate: existing?.costExchangeRate,
        ),
        quantity: quantity,
        weightKg: kilos,
        unitCost: unit,
        soldElsewhere: sold,
        soldElsewhereCurrency: sold > 0 ? _soldCurrency : MoneyCurrency.ars,
        soldElsewhereExchangeRate: sold > 0
            ? _frozenRate(
                amount: sold,
                currency: _soldCurrency,
                previousAmount: existing?.soldElsewhere,
                previousCurrency: existing?.soldElsewhereCurrency,
                previousRate: existing?.soldElsewhereExchangeRate,
              )
            : null,
        date: DateTime.utc(_date.year, _date.month, _date.day),
        transportId: _chosenTransport(store)?.id ?? '',
        transportExpense: _keptTransportExpense(store, existing),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        deletedAt: existing?.deletedAt,
      );
      await store.upsertLot(lot);
      if (!mounted) return;
      Navigator.pop(context, store.lotById(lot.id) ?? lot);
    } catch (error, stack) {
      debugPrint('Lot save failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackBar.show(context, content: Text('No se pudo guardar el lote.'));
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

  String _moneyHint(MoneyCurrency currency) {
    return currency == MoneyCurrency.usd ? 'Ej. 15,50' : 'Ej. 150.000';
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

  Future<void> _toggleCurrency({required bool costField}) async {
    final current = costField ? _costCurrency : _soldCurrency;
    final next = current == MoneyCurrency.usd
        ? MoneyCurrency.ars
        : MoneyCurrency.usd;
    final rate = await _rateForDollars();
    if (!mounted || rate == null) return;
    final controller = costField ? _cost : _soldElsewhere;
    final parsed = _parseMoney(controller.text, current);
    setState(() {
      if (costField) {
        _costCurrency = next;
      } else {
        _soldCurrency = next;
      }
      if (parsed != null) {
        final converted = MoneyQuote(
          amount: parsed,
          currency: current,
        ).amountIn(next, currentRate: rate);
        if (converted != null) {
          _setText(controller, _moneyText(converted, next));
        }
      }
    });
    if (costField) _recalculateUnit();
  }

  Transport? _chosenTransport(AppStore store) {
    final query = _transportQuery.trim();
    if (query.isEmpty) return null;
    final selected = store.transportById(_transportId);
    if (selected != null &&
        selected.displayName.toLowerCase() == query.toLowerCase()) {
      return selected;
    }
    return store.resolveTransport(query);
  }

  double _keptTransportExpense(AppStore store, Lot? existing) {
    final transport = _chosenTransport(store);
    if (transport == null || existing == null) return 0;
    if (transport.id != existing.transportId) return 0;
    return existing.transportExpense;
  }

  Widget _transportField(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Autocomplete<Transport>(
                key: ValueKey('lot-transport-field-$_transportPickerVersion'),
                initialValue: TextEditingValue(text: _transportQuery),
                displayStringForOption: (transport) => transport.displayName,
                optionsBuilder: (value) {
                  return context.read<AppStore>().transportSuggestions(
                    value.text,
                  );
                },
                onSelected: (transport) {
                  setState(() {
                    _transportQuery = transport.displayName;
                    _transportId = transport.id;
                    _transportError = null;
                  });
                },
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) {
                      return TextField(
                        key: const ValueKey('lot-transport'),
                        controller: controller,
                        focusNode: focusNode,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Transporte (opcional)',
                          hintText: 'Ej. Envío marzo',
                        ),
                        onChanged: (value) {
                          _transportQuery = value;
                          final selected = context
                              .read<AppStore>()
                              .resolveTransport(value);
                          _transportId = selected?.id ?? '';
                          if (_transportError != null) {
                            setState(() => _transportError = null);
                          }
                        },
                        onSubmitted: (_) => onFieldSubmitted(),
                      );
                    },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const ValueKey('add-lot-transport'),
              tooltip: 'Nuevo transporte',
              onPressed: _createTransport,
              style: IconButton.styleFrom(
                foregroundColor: AppColors.terracotta,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? AppColors.terracotta.withValues(alpha: 0.16)
                    : AppColors.terracottaChip,
                fixedSize: const Size(48, 48),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
              ),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        if (_transportError != null) ...[
          const SizedBox(height: 6),
          Text(
            _transportError!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.stockLow),
          ),
        ],
      ],
    );
  }

  Future<void> _createTransport() async {
    final created = await showTransportForm(context);
    if (!mounted || created == null) return;
    setState(() {
      _transportId = created.id;
      _transportQuery = created.displayName;
      _transportPickerVersion++;
      _transportError = null;
    });
  }
}

class _CurrencyButton extends StatelessWidget {
  const _CurrencyButton({
    required this.fieldKey,
    required this.currency,
    required this.onPressed,
  });

  final Key fieldKey;
  final MoneyCurrency currency;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      key: fieldKey,
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: AppColors.terracotta,
      ),
      onPressed: onPressed,
      child: Text(currency == MoneyCurrency.usd ? 'USD' : 'ARS'),
    );
  }
}
