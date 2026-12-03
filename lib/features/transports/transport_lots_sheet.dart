import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../models/lot.dart';
import '../../models/transport.dart';
import '../../theme/tokens.dart';
import '../customers/customer_sheets.dart';

Future<void> showTransportLotsSheet(BuildContext context, Transport transport) {
  return showWhiteSheet<void>(
    context: context,
    builder: (context) => _TransportLotsSheet(transportId: transport.id),
  );
}

class _TransportLotsSheet extends StatefulWidget {
  const _TransportLotsSheet({required this.transportId});

  final String transportId;

  @override
  State<_TransportLotsSheet> createState() => _TransportLotsSheetState();
}

class _TransportLotsSheetState extends State<_TransportLotsSheet> {
  late final Set<String> _selected;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    _selected = {
      for (final lot in store.lotsForTransport(widget.transportId)) lot.id,
    };
  }

  List<Lot> _available(AppStore store) {
    final lots =
        [
          for (final lot in store.lots)
            if (lot.transportId.isEmpty ||
                lot.transportId == widget.transportId)
              lot,
        ]..sort(
          (a, b) => a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          ),
        );
    return lots;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final lots = _available(store);
    return SizedBox(
      key: const ValueKey('transport-lots-sheet'),
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Material(
        color: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lotes del transporte',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Un lote puede estar en un solo transporte.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                  ),
                ],
              ),
            ),
            Expanded(
              child: lots.isEmpty
                  ? const Center(child: Text('No hay lotes libres.'))
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: [
                        for (final lot in lots)
                          CheckboxListTile(
                            key: ValueKey('transport-lot-${lot.id}'),
                            value: _selected.contains(lot.id),
                            title: Text(lot.displayName),
                            subtitle: Text(lot.dateLabel),
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: _saving
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked ?? false) {
                                        _selected.add(lot.id);
                                      } else {
                                        _selected.remove(lot.id);
                                      }
                                    });
                                  },
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton(
                key: const ValueKey('save-transport-lots'),
                onPressed: lots.isEmpty || _saving ? null : _save,
                child: const Text('Asignar lotes'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<AppStore>().setTransportLots(
        widget.transportId,
        _selected.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context);
    } catch (error, stack) {
      debugPrint('Transport lots save failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _saving = false);
    }
  }
}
