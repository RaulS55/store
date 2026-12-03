import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/company.dart';
import '../../theme/tokens.dart';
import '../customers/customer_sheets.dart';

/// Asks for the peso value of one dollar. Returns null when dismissed.
Future<double?> showDollarRateSheet(BuildContext context, {double? initial}) {
  return showWhiteSheet<double>(
    context: context,
    builder: (context) => _DollarRateSheet(initial: initial),
  );
}

class _DollarRateSheet extends StatefulWidget {
  const _DollarRateSheet({this.initial});

  final double? initial;

  @override
  State<_DollarRateSheet> createState() => _DollarRateSheetState();
}

class _DollarRateSheetState extends State<_DollarRateSheet> {
  late final TextEditingController _rate;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _rate = TextEditingController(
      text: initial == null ? '' : formatDollarRate(initial),
    );
  }

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  void _save() {
    final rate = parseDollarRate(_rate.text);
    if (rate == null) {
      setState(() => _error = 'Ingresá un valor mayor a cero.');
      return;
    }
    Navigator.of(context).pop(rate);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Asigná el valor del dólar',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text('Ingresá cuántos pesos vale 1 dólar.'),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('dollar-rate-sheet-input'),
              controller: _rate,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Valor del dólar',
                hintText: 'Ej. 1.500',
                prefixText: r'$ ',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  key: const ValueKey('dollar-rate-cancel'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('save-dollar-rate'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.terracotta,
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: _save,
                  child: const Text('Usar esta cotización'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
