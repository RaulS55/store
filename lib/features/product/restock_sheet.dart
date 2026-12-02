import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../models/lot.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/qty_stepper.dart';
import '../customers/customer_sheets.dart';

Future<void> showRestockSheet(BuildContext context, String productId) {
  return showWhiteSheet<void>(
    context: context,
    builder: (context) => _RestockSheet(productId: productId),
  );
}

class _RestockSheet extends StatefulWidget {
  const _RestockSheet({required this.productId});

  final String productId;

  @override
  State<_RestockSheet> createState() => _RestockSheetState();
}

class _RestockSheetState extends State<_RestockSheet> {
  final _adds = <String, int>{};
  final _weight = TextEditingController();
  String _lotQuery = '';
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final product = store.productById(widget.productId);
    if (product == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('No encontramos esta prenda.'),
      );
    }
    if (product.byWeight) return _weightBody(store, product);
    final variants = [...product.variants]..sort(ProductVariant.compare);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              'Reponer stock',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'El lote es opcional. Si no elegís uno, las unidades entran en el lote más reciente. El stock anterior sigue en su lote.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
            const SizedBox(height: 16),
            Text(
              'Lote (opcional)',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Autocomplete<Lot>(
              displayStringForOption: (lot) => lot.displayName,
              optionsBuilder: (value) =>
                  store.lotSuggestions(value.text, byWeight: false),
              onSelected: (lot) => _lotQuery = lot.displayName,
              fieldViewBuilder:
                  (context, controller, focusNode, onFieldSubmitted) {
                    return TextFormField(
                      key: const ValueKey('restock-lot'),
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(
                        hintText: 'Opcional. Ej. Lote feria',
                      ),
                      onChanged: (value) => _lotQuery = value,
                      onFieldSubmitted: (_) => onFieldSubmitted(),
                    );
                  },
            ),
            const SizedBox(height: 16),
            for (final variant in variants) ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${variant.size} · ${variant.color}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${variant.stock} en stock',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.mutedText),
                        ),
                      ],
                    ),
                  ),
                  QtyStepper(
                    value: _adds[variant.key] ?? 0,
                    min: 0,
                    max: 999,
                    onChanged: (value) {
                      setState(() => _adds[variant.key] = value);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: AppColors.stockLow)),
              const SizedBox(height: 12),
            ],
            FilledButton(
              key: const ValueKey('confirm-restock'),
              onPressed: _saving ? null : () => _save(store, product),
              child: Text(_saving ? 'Guardando…' : 'Reponer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(AppStore store, Product product) async {
    final query = _lotQuery.trim();
    String? lotId;
    if (query.isNotEmpty) {
      final lot = store.resolveLot(query, byWeight: false);
      if (lot == null) {
        setState(() => _error = 'Elegí un lote de la lista');
        return;
      }
      lotId = lot.id;
    }
    final quantities = {
      for (final entry in _adds.entries)
        if (entry.value > 0) entry.key: entry.value,
    };
    if (quantities.isEmpty) {
      setState(() => _error = 'Indicá cuántas unidades sumar');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await store.restockProduct(
      productId: product.id,
      lotId: lotId,
      quantities: quantities,
    );
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = 'No se pudo reponer el stock.';
      });
      return;
    }
    Navigator.of(context).pop();
    AppSnackBar.show(context, content: const Text('Stock repuesto'));
  }

  Widget _weightBody(AppStore store, Product product) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reponer stock',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Sumá kilos. Si elegís otro lote por kilo, todo el peso pasa a ese lote.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
          const SizedBox(height: 16),
          Text(
            'Lote por kilo (opcional)',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          Autocomplete<Lot>(
            displayStringForOption: (lot) => lot.displayName,
            optionsBuilder: (value) =>
                store.lotSuggestions(value.text, byWeight: true),
            onSelected: (lot) => _lotQuery = lot.displayName,
            fieldViewBuilder:
                (context, controller, focusNode, onFieldSubmitted) {
                  return TextFormField(
                    key: const ValueKey('restock-lot'),
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(
                      hintText: 'Opcional. Solo lotes por kilo',
                    ),
                    onChanged: (value) => _lotQuery = value,
                    onFieldSubmitted: (_) => onFieldSubmitted(),
                  );
                },
          ),
          const SizedBox(height: 16),
          Text(
            product.weightKg <= 0
                ? 'Sin kilos cargados'
                : '${KiloFormat.of(product.weightKg)} kg en stock',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('restock-weight'),
            controller: _weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [KiloFormat.inputFormatter],
            decoration: const InputDecoration(
              labelText: 'Kilos a sumar',
              hintText: 'Ej. 2,5',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.stockLow)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('confirm-restock'),
            onPressed: _saving ? null : () => _saveWeight(store, product),
            child: Text(_saving ? 'Guardando…' : 'Reponer'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveWeight(AppStore store, Product product) async {
    final add = KiloFormat.parse(_weight.text);
    if (add == null) {
      setState(() => _error = 'Indicá cuántos kilos sumar');
      return;
    }
    final query = _lotQuery.trim();
    String? lotId;
    if (query.isNotEmpty) {
      final lot = store.resolveLot(query, byWeight: true);
      if (lot == null) {
        setState(() => _error = 'Elegí un lote por kilo');
        return;
      }
      lotId = lot.id;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final saved = await store.restockWeight(
      productId: product.id,
      addKg: add,
      lotId: lotId,
    );
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = 'No se pudo reponer el stock.';
      });
      return;
    }
    Navigator.of(context).pop();
    AppSnackBar.show(context, content: const Text('Stock repuesto'));
  }
}
