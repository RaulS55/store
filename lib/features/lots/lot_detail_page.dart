import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/money.dart';
import '../../models/lot.dart';
import '../../models/lot_stats.dart';
import '../../theme/tokens.dart';
import 'lot_actions.dart';
import 'lot_products_sheet.dart';
import 'lot_sheets.dart';
import 'lot_size_counts.dart';

String _lotMoney(BuildContext context, double value) {
  final store = context.watch<AppStore>();
  final view = moneyView(
    showPricesInDollars: store.showPricesInDollars,
    dollarRate: store.dollarRate,
  );
  if (view == MoneyCurrency.usd) return formatQuotedAmount(value, view);
  return MoneyFormat.compact(value);
}

class LotDetailPage extends StatefulWidget {
  const LotDetailPage({super.key, required this.lotId});

  final String lotId;

  @override
  State<LotDetailPage> createState() => _LotDetailPageState();
}

class _LotDetailPageState extends State<LotDetailPage> {
  bool _countReservedAsSold = false;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final lot = store.lotById(widget.lotId);
    if (lot == null) {
      return SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No encontramos este lote.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.go('/lotes'),
                child: const Text('Volver a lotes'),
              ),
            ],
          ),
        ),
      );
    }

    final stats = store.statsForLot(
      lot,
      countReservedAsSold: _countReservedAsSold,
    );
    final showStats = canViewLotStats(context);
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
                    context.go('/lotes');
                  }
                },
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lot.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 14,
                          color: AppColors.slate,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          lot.dateLabel,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.slate),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('lot-products'),
                tooltip: 'Prendas del lote',
                onPressed: () => showLotProductsSheet(context, lot),
                icon: const Icon(Icons.checkroom_outlined),
              ),
              IconButton(
                tooltip: 'Editar',
                onPressed: () => showLotForm(context, lot: lot),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                key: ValueKey('delete-lot-${lot.id}'),
                tooltip: 'Eliminar',
                onPressed: () async {
                  await deleteLotWithConfirm(context: context, lot: lot);
                  if (!context.mounted) return;
                  if (context.read<AppStore>().lotById(lot.id) != null) return;
                  context.go('/lotes');
                },
                style: IconButton.styleFrom(
                  foregroundColor: AppColors.stockLow,
                ),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 4),
          CheckboxListTile(
            key: const ValueKey('lot-count-reserved-as-sold'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Contar reservadas como vendidas'),
            value: _countReservedAsSold,
            onChanged: (value) {
              setState(() => _countReservedAsSold = value ?? false);
            },
          ),
          const SizedBox(height: 4),
          if (showStats)
            _LotStats(
              lot: lot,
              stats: stats,
              wide: wide,
              countReservedAsSold: _countReservedAsSold,
            )
          else ...[
            _Section(
              title: 'Prendas',
              icon: Icons.checkroom_outlined,
              children: [
                Text(
                  _summary(lot, stats),
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
                ),
              ],
            ),
            if (!lot.byWeight && stats.sizes.length > 1) ...[
              const SizedBox(height: 12),
              _SizeSection(
                sizes: stats.sizes,
                onTap: (label) => showLotShareSheet(
                  context,
                  lot: lot,
                  size: label,
                  countReservedAsSold: _countReservedAsSold,
                ),
              ),
            ],
            if (!lot.byWeight && stats.categories.length > 1) ...[
              const SizedBox(height: 12),
              _CategorySection(
                categories: stats.categories,
                onTap: (label) => showLotShareSheet(
                  context,
                  lot: lot,
                  category: label,
                  countReservedAsSold: _countReservedAsSold,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String _summary(Lot lot, LotStats stats) {
    final quantity = lot.byWeight
        ? '${KiloFormat.of(lot.weightKg!)} kg'
        : lot.quantity == null
        ? 'Cantidad no cargada'
        : '${lot.quantity} unidades';
    final garments = stats.garmentUnits == 1
        ? '1 prenda'
        : '${stats.garmentUnits} prendas';
    return '$quantity · $garments';
  }
}

class _LotStats extends StatelessWidget {
  const _LotStats({
    required this.lot,
    required this.stats,
    required this.wide,
    required this.countReservedAsSold,
  });

  final Lot lot;
  final LotStats stats;
  final bool wide;
  final bool countReservedAsSold;

  @override
  Widget build(BuildContext context) {
    final recoveredPercent = stats.recoveredPercent;
    final recovery = _RecoveryCard(
      percent: recoveredPercent,
      profit: stats.currentProfit,
      includesTransport: lot.transportExpense > 0,
    );
    final garments = _Section(
      title: 'Prendas',
      icon: Icons.checkroom_outlined,
      children: [
        if (!lot.byWeight) ...[
          _UnitBreakdown(stats: stats),
          const SizedBox(height: 8),
          _StatLine(
            icon: Icons.checkroom_outlined,
            label: 'Cantidad de unidades',
            value: stats.garmentUnits == 1
                ? '1 prenda'
                : '${stats.garmentUnits} prendas',
          ),
        ] else
          _StatLine(
            icon: Icons.scale_outlined,
            label: 'Kilos',
            value: '${KiloFormat.of(lot.weightKg!)} kg',
          ),
        _StatLine(
          icon: Icons.payments_outlined,
          label: 'Recaudación total',
          value: _lotMoney(context, stats.garmentValue),
        ),
      ],
    );
    final money = _Section(
      title: 'Cifras',
      icon: Icons.account_balance_wallet_outlined,
      children: [_CifrasBody(lot: lot, stats: stats)],
    );

    final sizes = !lot.byWeight && stats.sizes.length > 1
        ? _SizeSection(
            sizes: stats.sizes,
            onTap: (label) => showLotShareSheet(
              context,
              lot: lot,
              size: label,
              countReservedAsSold: countReservedAsSold,
            ),
          )
        : null;
    final categories = !lot.byWeight && stats.categories.length > 1
        ? _CategorySection(
            categories: stats.categories,
            onTap: (label) => showLotShareSheet(
              context,
              lot: lot,
              category: label,
              countReservedAsSold: countReservedAsSold,
            ),
          )
        : null;
    if (!wide) {
      return Column(
        children: [
          recovery,
          const SizedBox(height: 12),
          garments,
          if (sizes != null) ...[const SizedBox(height: 12), sizes],
          if (categories != null) ...[const SizedBox(height: 12), categories],
          const SizedBox(height: 12),
          money,
        ],
      );
    }
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: recovery),
            const SizedBox(width: 12),
            Expanded(child: garments),
          ],
        ),
        if (sizes != null) ...[const SizedBox(height: 12), sizes],
        if (categories != null) ...[const SizedBox(height: 12), categories],
        const SizedBox(height: 12),
        money,
      ],
    );
  }
}

class _SizeSection extends StatelessWidget {
  const _SizeSection({required this.sizes, required this.onTap});

  final List<LotSizeCount> sizes;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Talles',
      icon: Icons.straighten,
      children: [
        LotShareTable(
          column: 'Talle',
          tableKey: const ValueKey('lot-size-table'),
          onRowTap: (row) => onTap(row.label),
          rows: [
            for (final size in sizes)
              LotShareRow(
                label: size.label,
                available: size.available,
                reserved: size.reserved,
                sold: size.sold,
              ),
          ],
        ),
      ],
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({required this.categories, required this.onTap});

  final List<LotCategoryCount> categories;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Categorías',
      icon: Icons.category_outlined,
      children: [
        LotShareTable(
          column: 'Categoría',
          tableKey: const ValueKey('lot-category-table'),
          onRowTap: (row) => onTap(row.label),
          rows: [
            for (final category in categories)
              LotShareRow(
                label: category.category,
                available: category.available,
                reserved: category.reserved,
                sold: category.sold,
              ),
          ],
        ),
      ],
    );
  }
}

class _RecoveryCard extends StatelessWidget {
  const _RecoveryCard({
    required this.percent,
    required this.profit,
    this.includesTransport = false,
  });

  final double percent;
  final double profit;
  final bool includesTransport;

  @override
  Widget build(BuildContext context) {
    final complete = percent >= 100;
    final theme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _RecoveryRing(percent: percent),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (complete) ...[
                    Text(
                      'Ganancia',
                      style: theme.labelMedium?.copyWith(
                        color: AppColors.slate,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _lotMoney(context, profit),
                        style: theme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: profit > 0 ? AppColors.stockOk : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    'Recuperado',
                    style: theme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    includesTransport
                        ? 'Porcentaje del precio del lote más los gastos de transporte ya cubierto con lo vendido en la app y por otro medio.'
                        : 'Porcentaje del precio del lote ya cubierto con lo vendido en la app y por otro medio.',
                    style: theme.bodySmall?.copyWith(color: AppColors.slate),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecoveryRing extends StatelessWidget {
  const _RecoveryRing({required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 92,
      height: 92,
      child: CustomPaint(
        painter: _RecoveryRingPainter(
          recovered: percent / 100,
          color: AppColors.stockOk,
          track: isDark ? AppColors.darkMuted : AppColors.lightMuted,
        ),
        child: Center(
          child: Text(
            '${PercentFormat.of(percent)}%',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _RecoveryRingPainter extends CustomPainter {
  const _RecoveryRingPainter({
    required this.recovered,
    required this.color,
    required this.track,
  });

  final double recovered;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arc, 0, math.pi * 2, false, paint..color = track);
    if (recovered <= 0) return;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      math.pi * 2 * recovered.clamp(0, 1),
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _RecoveryRingPainter oldDelegate) {
    return oldDelegate.recovered != recovered ||
        oldDelegate.color != color ||
        oldDelegate.track != track;
  }
}

class _UnitBreakdown extends StatelessWidget {
  const _UnitBreakdown({required this.stats});

  final LotStats stats;

  @override
  Widget build(BuildContext context) {
    final total = stats.soldUnits + stats.reservedUnits + stats.availableUnits;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ShareBar(
          sold: stats.soldUnits,
          reserved: stats.reservedUnits,
          available: stats.availableUnits,
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _ShareState(
                color: AppColors.stockOk,
                label: 'Vendidas',
                units: stats.soldUnits,
                percent: _share(stats.soldUnits, total),
                money: stats.soldInAppValue,
              ),
            ),
            Expanded(
              child: _ShareState(
                color: AppColors.warning,
                label: 'Reservadas',
                units: stats.reservedUnits,
                percent: _share(stats.reservedUnits, total),
                money: stats.reservedValue,
              ),
            ),
            Expanded(
              child: _ShareState(
                color: AppColors.terracotta,
                label: 'Sin vender',
                units: stats.availableUnits,
                percent: _share(stats.availableUnits, total),
                money: stats.availableValue,
              ),
            ),
          ],
        ),
      ],
    );
  }

  double _share(int units, int total) {
    if (total <= 0) return 0;
    return units / total * 100;
  }
}

class _ShareBar extends StatelessWidget {
  const _ShareBar({
    required this.sold,
    required this.reserved,
    required this.available,
  });

  final int sold;
  final int reserved;
  final int available;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = sold + reserved + available;
    final track = isDark ? AppColors.darkMuted : AppColors.lightMuted;
    final segments = <Widget>[
      if (sold > 0)
        Expanded(
          flex: sold,
          child: const ColoredBox(color: AppColors.stockOk),
        ),
      if (reserved > 0)
        Expanded(
          flex: reserved,
          child: const ColoredBox(color: AppColors.warning),
        ),
      if (available > 0)
        Expanded(
          flex: available,
          child: const ColoredBox(color: AppColors.terracotta),
        ),
    ];
    return ClipRRect(
      key: const ValueKey('lot-share-bar'),
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: SizedBox(
        height: 12,
        child: total == 0
            ? ColoredBox(color: track)
            : Row(
                key: const ValueKey('lot-share-bar-row'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: segments,
              ),
      ),
    );
  }
}

class _ShareState extends StatelessWidget {
  const _ShareState({
    required this.color,
    required this.label,
    required this.units,
    required this.percent,
    required this.money,
  });

  final Color color;
  final String label;
  final int units;
  final double percent;
  final double money;

  @override
  Widget build(BuildContext context) {
    final detail = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text('$units', style: detail?.copyWith(fontWeight: FontWeight.w700)),
        Text(
          '${PercentFormat.of(percent)}%',
          style: detail?.copyWith(color: AppColors.slate),
        ),
        Text(
          _lotMoney(context, money),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: detail?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.terracotta),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _CifrasBody extends StatelessWidget {
  const _CifrasBody({required this.lot, required this.stats});

  final Lot lot;
  final LotStats stats;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final view = moneyView(
      showPricesInDollars: store.showPricesInDollars,
      dollarRate: store.dollarRate,
    );
    final rate = store.dollarRate;
    String money(double value) {
      if (view == MoneyCurrency.usd) return formatQuotedAmount(value, view);
      return MoneyFormat.compact(value);
    }

    final cost = lot.shownCost(view, currentRate: rate);
    final transportExpense = lot.shownTransportExpense(view, currentRate: rate);
    final effectiveCost = cost + transportExpense;
    final purchaseUnit = lot.shownUnitCost(view, currentRate: rate);
    final unitWithExpenses = lot.shownEffectiveUnitCost(
      view,
      currentRate: rate,
    );
    final unitLabel = lot.byWeight ? 'Precio por kilo' : 'Precio unitario';
    final elsewhere = lot.shownSoldElsewhere(view, currentRate: rate);
    final profitColor = stats.currentProfit > 0 ? AppColors.stockOk : null;
    final expectedProfitColor = stats.expectedProfit > 0
        ? AppColors.stockOk
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _HeroAmount(label: 'Precio del lote', value: money(cost)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _HeroAmount(
                label: 'Ganancia actual',
                value: money(stats.currentProfit),
                valueColor: profitColor,
                large: true,
              ),
            ),
          ],
        ),
        if (transportExpense > 0) ...[
          const SizedBox(height: 12),
          _MoneyPair(
            color: AppColors.terracotta,
            label: 'Gastos de transporte',
            value: money(transportExpense),
          ),
          _MoneyPair(
            color: AppColors.charcoal,
            label: 'Precio con gastos',
            value: money(effectiveCost),
          ),
          if (purchaseUnit != null)
            _MoneyPair(
              color: AppColors.slate,
              label: unitLabel,
              value: money(purchaseUnit),
            ),
          if (unitWithExpenses != null)
            _MoneyPair(
              color: AppColors.slate,
              label: '$unitLabel con gastos',
              value: money(unitWithExpenses),
            ),
        ],
        const SizedBox(height: 16),
        Text(
          'Total esperado',
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: AppColors.slate),
        ),
        const SizedBox(height: 2),
        Text(
          money(stats.expectedValue),
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        _ExpectedBar(
          sold: stats.soldValue,
          reserved: stats.reservedValue,
          expected: stats.expectedValue,
        ),
        const SizedBox(height: 8),
        _MoneyPair(
          color: AppColors.stockOk,
          label: 'Total vendido',
          value: money(stats.soldValue),
        ),
        _MoneyPair(
          color: AppColors.warning,
          label: 'Total reservado',
          value: money(stats.reservedValue),
        ),
        const SizedBox(height: 8),
        _ExpectedProfit(
          value: money(stats.expectedProfit),
          percent: _expectedProfitPercent(stats.expectedProfit, effectiveCost),
          valueColor: expectedProfitColor,
        ),
        if (transportExpense <= 0 && lot.byWeight && purchaseUnit != null)
          _StatLine(
            icon: Icons.sell_outlined,
            label: 'Precio por kilo',
            value: money(purchaseUnit),
          )
        else if (transportExpense <= 0 && stats.unitPrice != null)
          _StatLine(
            icon: Icons.sell_outlined,
            label: 'Precio unitario',
            value: money(stats.unitPrice!),
          ),
        if (lot.soldElsewhere > 0)
          _StatLine(
            icon: Icons.storefront_outlined,
            label: 'Vendido en otro medio',
            value: money(elsewhere),
          ),
      ],
    );
  }
}

class _HeroAmount extends StatelessWidget {
  const _HeroAmount({
    required this.label,
    required this.value,
    this.valueColor,
    this.large = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.labelMedium?.copyWith(color: AppColors.slate),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: (large ? theme.headlineSmall : theme.titleLarge)?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _ExpectedBar extends StatelessWidget {
  const _ExpectedBar({
    required this.sold,
    required this.reserved,
    required this.expected,
  });

  final double sold;
  final double reserved;
  final double expected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = isDark ? AppColors.darkMuted : AppColors.lightMuted;
    final rest = expected - sold - reserved;
    final segments = <Widget>[
      if (sold > 0)
        Expanded(
          flex: _share(sold),
          child: const ColoredBox(color: AppColors.stockOk),
        ),
      if (reserved > 0)
        Expanded(
          flex: _share(reserved),
          child: const ColoredBox(color: AppColors.warning),
        ),
      if (rest > 0)
        Expanded(
          flex: _share(rest),
          child: const ColoredBox(color: AppColors.terracotta),
        ),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: SizedBox(
        height: 12,
        child: expected <= 0 || segments.isEmpty
            ? ColoredBox(color: track)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: segments,
              ),
      ),
    );
  }

  int _share(double value) {
    if (expected <= 0 || value <= 0) return 0;
    final share = (value / expected * 1000).round();
    return share < 1 ? 1 : share;
  }
}

class _MoneyPair extends StatelessWidget {
  const _MoneyPair({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpectedProfit extends StatelessWidget {
  const _ExpectedProfit({
    required this.value,
    required this.percent,
    this.valueColor,
  });

  final String value;
  final String percent;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = valueColor ?? AppColors.slate;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Ganancia esperada',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            percent,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

String _expectedProfitPercent(double profit, double cost) {
  if (cost <= 0) return '0%';
  return '${PercentFormat.of(profit / cost * 100)}%';
}

class _StatLine extends StatelessWidget {
  const _StatLine({
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? iconColor;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = iconColor ?? AppColors.terracotta;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: tint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
