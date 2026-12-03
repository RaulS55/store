import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../data/catalog_guest_store.dart';
import '../data/formatters.dart';
import '../data/money.dart';
import '../models/product.dart';
import '../theme/tokens.dart';

class OfferPrice extends StatelessWidget {
  const OfferPrice({
    super.key,
    required this.product,
    this.saleStyle,
    this.labeled = false,
    this.showBadge = true,
    this.alignment = CrossAxisAlignment.start,
    this.prefix,
    this.quote = false,
  });

  final Product product;
  final TextStyle? saleStyle;
  final bool labeled;
  final bool showBadge;
  final CrossAxisAlignment alignment;
  final String? prefix;

  /// Converts [product] with the company dollar rate. Orders stay unquoted.
  final bool quote;

  String _money(double value, {required bool labeled}) =>
      labeled ? MoneyFormat.labeled(value) : MoneyFormat.compact(value);

  String _quoted(
    MoneyQuote amount,
    MoneyCurrency view,
    double? rate, {
    required bool labeled,
  }) {
    final shown = amount.amountIn(view, currentRate: rate);
    if (shown == null) {
      return _plain(amount.amount, amount.currency, labeled: labeled);
    }
    return _plain(shown, view, labeled: labeled);
  }

  String _plain(double value, MoneyCurrency currency, {required bool labeled}) {
    if (currency == MoneyCurrency.ars) {
      final cents = (value.abs() * 100).round() % 100;
      if (cents == 0) return _money(value, labeled: labeled);
      return formatQuotedAmount(value, currency);
    }
    return formatQuotedAmount(value, currency);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final priceStyle =
        saleStyle ??
        theme.textTheme.titleSmall?.copyWith(
          color: AppColors.terracotta,
          fontWeight: FontWeight.w700,
        );
    final sku = prefix?.trim() ?? '';
    final quoteSettings = _quoteSettings(context, watchStore: quote);
    final client = quoteSettings?.client ?? false;
    final quoting = quote || client;
    final showLabel = labeled && !client;
    final view = client
        ? MoneyCurrency.ars
        : quoting
        ? moneyView(
            showPricesInDollars: quoteSettings?.show ?? false,
            dollarRate: quoteSettings?.rate,
          )
        : MoneyCurrency.ars;
    final list = quoting
        ? _quoted(
            product.listQuote,
            view,
            quoteSettings?.rate,
            labeled: showLabel,
          )
        : _money(product.price, labeled: showLabel);
    final selling = quoting
        ? _quoted(
            product.sellingQuote,
            view,
            quoteSettings?.rate,
            labeled: showLabel,
          )
        : _money(product.sellingPrice, labeled: showLabel);
    if (!product.onSale) {
      return Text(sku.isEmpty ? list : '$sku · $list', style: priceStyle);
    }

    final listStyle = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.mutedText,
      decoration: TextDecoration.lineThrough,
      decorationColor: AppColors.mutedText,
    );
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (sku.isNotEmpty)
          Text(
            sku,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.mutedText,
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showBadge) ...[const OfferBadge(), const SizedBox(width: 6)],
            Text(
              list,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: listStyle,
            ),
          ],
        ),
        Text(
          selling,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: priceStyle,
        ),
      ],
    );
  }
}

({bool show, double? rate, bool client})? _quoteSettings(
  BuildContext context, {
  required bool watchStore,
}) {
  try {
    final company = context.watch<CatalogGuestStore>().company;
    return (show: false, rate: company?.dollarRate, client: true);
  } on ProviderNotFoundException {
    if (!watchStore) return null;
    try {
      final store = context.watch<AppStore>();
      return (
        show: store.showPricesInDollars,
        rate: store.dollarRate,
        client: false,
      );
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class OfferBadge extends StatelessWidget {
  const OfferBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.terracotta,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        'Oferta',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 10,
          height: 1.1,
        ),
      ),
    );
  }
}
