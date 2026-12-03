import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/money.dart';
import '../../models/transport.dart';
import '../../models/transport_stats.dart';
import '../../theme/tokens.dart';
import '../../widgets/search_field.dart';
import '../lots/lot_actions.dart';
import 'transport_sheets.dart';

class TransportsPage extends StatefulWidget {
  const TransportsPage({super.key});

  @override
  State<TransportsPage> createState() => _TransportsPageState();
}

class _TransportsPageState extends State<TransportsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final query = _search.text.trim().toLowerCase();
    final transports = [
      for (final transport in store.transports)
        if (_matches(transport, query)) transport,
    ];
    final wide = AppBreakpoints.isWide(context);
    final hPad = wide ? 24.0 : 20.0;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, wide ? 20 : 16, hPad, 8),
            child: wide
                ? Row(
                    children: [
                      Expanded(child: _title(context)),
                      SizedBox(width: 360, child: _searchField()),
                      const SizedBox(width: 8),
                      _newButton(context),
                    ],
                  )
                : Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: _title(context)),
                          _newButton(context),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _searchField(),
                    ],
                  ),
          ),
          Expanded(
            child: transports.isEmpty
                ? _EmptyTransports(searching: query.isNotEmpty)
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 24),
                    itemCount: transports.length,
                    itemBuilder: (context, index) {
                      final transport = transports[index];
                      return _TransportCard(
                        transport: transport,
                        lotCount: store.lotsForTransport(transport.id).length,
                        onTap: () => context.go('/transportes/${transport.id}'),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Transportes',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Agrupá lotes y repartí los gastos del envío.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
        ),
      ],
    );
  }

  Widget _searchField() {
    return SearchField(
      key: const ValueKey('transports-search'),
      controller: _search,
      hint: 'Buscar transporte o fecha...',
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _newButton(BuildContext context) {
    return FilledButton.icon(
      key: const ValueKey('new-transport'),
      onPressed: () => showTransportForm(context),
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Nuevo transporte'),
    );
  }

  bool _matches(Transport transport, String query) {
    if (query.isEmpty) return true;
    return transport.displayName.toLowerCase().contains(query) ||
        transport.dateLabel.toLowerCase().contains(query);
  }
}

class _TransportCard extends StatelessWidget {
  const _TransportCard({
    required this.transport,
    required this.lotCount,
    required this.onTap,
  });

  final Transport transport;
  final int lotCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final amount = transport.shownExpenses(view, currentRate: store.dollarRate);
    final money = view == MoneyCurrency.usd
        ? formatQuotedAmount(amount, view)
        : MoneyFormat.compact(amount);
    final pending = transport.split == null && lotCount > 0;
    final showStats = canViewLotStats(context);
    final lots = store.lotsForTransport(transport.id);
    final stats = showStats
        ? computeTransportStats(
            transport: transport,
            lots: lots,
            lotStats: [for (final lot in lots) store.statsForLot(lot)],
            view: view,
            currentRate: store.dollarRate,
          )
        : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transport.displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${transport.dateLabel} · $money · ${_lotLabel(lotCount)}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                    ),
                    if (pending) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Sin repartir',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.terracotta,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (stats != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: stats.recoveredPercent / 100,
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
                            '${PercentFormat.of(stats.recoveredPercent)}%',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: stats.recoveredPercent > 0
                                      ? AppColors.stockOk
                                      : AppColors.slate,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'recuperado del total con gastos',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  String _lotLabel(int count) {
    if (count == 1) return '1 lote';
    return '$count lotes';
  }
}

class _EmptyTransports extends StatelessWidget {
  const _EmptyTransports({required this.searching});

  final bool searching;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            searching ? Icons.search_off : Icons.local_shipping_outlined,
            size: 36,
            color: AppColors.slate,
          ),
          const SizedBox(height: 12),
          Text(
            searching
                ? 'No encontramos transportes'
                : 'Todavía no hay transportes',
          ),
        ],
      ),
    );
  }
}
