import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/money.dart';
import '../../models/lot.dart';
import '../../models/transport.dart';
import '../../models/transport_stats.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_snack_bar.dart';
import '../lots/lot_actions.dart';
import 'transport_lots_sheet.dart';
import 'transport_sheets.dart';

class TransportDetailPage extends StatelessWidget {
  const TransportDetailPage({super.key, required this.transportId});

  final String transportId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final transport = store.transportById(transportId);
    if (transport == null) {
      return SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No encontramos este transporte.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.go('/transportes'),
                child: const Text('Volver a transportes'),
              ),
            ],
          ),
        ),
      );
    }

    final lots = store.lotsForTransport(transport.id)
      ..sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
    final view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final rate = store.dollarRate;
    String money(double value) {
      if (view == MoneyCurrency.usd) return formatQuotedAmount(value, view);
      return MoneyFormat.compact(value);
    }

    final expenses = transport.shownExpenses(view, currentRate: rate);
    final showStats = canViewLotStats(context);
    final stats = showStats
        ? computeTransportStats(
            transport: transport,
            lots: lots,
            lotStats: [for (final lot in lots) store.statsForLot(lot)],
            view: view,
            currentRate: rate,
          )
        : null;
    final wide = AppBreakpoints.isWide(context);
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 8, wide ? 24 : 16, 24),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/transportes');
                  }
                },
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transport.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      transport.dateLabel,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('assign-transport-lots'),
                tooltip: 'Asignar lotes',
                onPressed: () => showTransportLotsSheet(context, transport),
                icon: const Icon(Icons.inventory_2_outlined),
              ),
              IconButton(
                tooltip: 'Editar',
                onPressed: () =>
                    showTransportForm(context, transport: transport),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                key: ValueKey('delete-transport-${transport.id}'),
                tooltip: 'Eliminar',
                onPressed: () async {
                  await deleteTransportWithConfirm(
                    context: context,
                    transport: transport,
                  );
                  if (!context.mounted) return;
                  if (context.read<AppStore>().transportById(transport.id) !=
                      null) {
                    return;
                  }
                  context.go('/transportes');
                },
                style: IconButton.styleFrom(
                  foregroundColor: AppColors.stockLow,
                ),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stats != null) ...[
            _TransportStatsCard(stats: stats, money: money),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gastos',
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: AppColors.slate),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    money(expenses),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    transport.split == null
                        ? 'Todavía no se repartieron los gastos.'
                        : transport.split == TransportSplit.equal
                        ? 'Repartidos en partes iguales.'
                        : 'Repartidos según el costo de cada lote.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('split-equal'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: lots.isEmpty
                            ? null
                            : () => _split(
                                context,
                                transport.id,
                                TransportSplit.equal,
                              ),
                        child: const Text('Partes iguales'),
                      ),
                      FilledButton.tonal(
                        key: const ValueKey('split-proportional'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: lots.isEmpty
                            ? null
                            : () => _split(
                                context,
                                transport.id,
                                TransportSplit.proportional,
                              ),
                        child: const Text('Según el costo'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Lotes',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (lots.isEmpty)
            Text(
              'Asigná lotes para repartir los gastos.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
            )
          else
            for (final lot in lots)
              _TransportLotTile(
                lot: lot,
                share: lot.transportExpense > 0
                    ? money(lot.shownTransportExpense(view, currentRate: rate))
                    : 'Sin gasto',
                recoveredPercent: showStats
                    ? store.statsForLot(lot).recoveredPercent
                    : null,
                onTap: () => context.push('/lotes/${lot.id}'),
              ),
        ],
      ),
    );
  }

  Future<void> _split(
    BuildContext context,
    String id,
    TransportSplit split,
  ) async {
    final applied = await context.read<AppStore>().distributeTransport(
      id,
      split,
    );
    if (!context.mounted || applied) return;
    AppSnackBar.show(
      context,
      content: const Text(
        'Para repartir según el costo, los lotes tienen que tener precio.',
      ),
    );
  }
}

class _TransportStatsCard extends StatelessWidget {
  const _TransportStatsCard({required this.stats, required this.money});

  final TransportStats stats;
  final String Function(double value) money;

  @override
  Widget build(BuildContext context) {
    final profitColor = stats.currentProfit > 0 ? AppColors.stockOk : null;
    final expectedColor = stats.expectedProfit > 0 ? AppColors.stockOk : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Amount(
                    label: 'Total invertido',
                    value: money(stats.invested),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Amount(
                    label: 'Recuperado',
                    value: money(stats.recovered),
                    detail: '${PercentFormat.of(stats.recoveredPercent)}%',
                    valueColor: stats.recovered > 0 ? AppColors.stockOk : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Line(label: 'Invertido en lotes', value: money(stats.lotCost)),
            _Line(label: 'Gastos de transporte', value: money(stats.expenses)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(
                value: stats.recoveredPercent / 100,
                minHeight: 8,
                color: AppColors.stockOk,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? AppColors.darkMuted
                    : AppColors.lightMuted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Porcentaje del total invertido, lotes más gastos, ya cubierto con lo vendido.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
            ),
            const SizedBox(height: 12),
            _Line(
              label: 'Ganancia actual',
              value: money(stats.currentProfit),
              valueColor: profitColor,
            ),
            _Line(label: 'Total esperado', value: money(stats.expected)),
            _Line(label: 'Reservado', value: money(stats.reserved)),
            _Line(
              label: 'Ganancia esperada',
              value: money(stats.expectedProfit),
              valueColor: expectedColor,
            ),
          ],
        ),
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({
    required this.label,
    required this.value,
    this.detail,
    this.valueColor,
  });

  final String label;
  final String value;
  final String? detail;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: AppColors.slate),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
        ),
        if (detail != null)
          Text(
            detail!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.slate,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _TransportLotTile extends StatelessWidget {
  const _TransportLotTile({
    required this.lot,
    required this.share,
    required this.recoveredPercent,
    required this.onTap,
  });

  final Lot lot;
  final String share;
  final double? recoveredPercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final percent = recoveredPercent;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        key: ValueKey('transport-member-${lot.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lot.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lot.dateLabel,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.slate),
                        ),
                      ],
                    ),
                  ),
                  Text(share),
                ],
              ),
              if (percent != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        child: LinearProgressIndicator(
                          value: percent / 100,
                          minHeight: 8,
                          color: AppColors.stockOk,
                          backgroundColor: isDark
                              ? AppColors.darkMuted
                              : AppColors.lightMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${PercentFormat.of(percent)}%',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: percent > 0
                            ? AppColors.stockOk
                            : AppColors.slate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'recuperado del lote',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
