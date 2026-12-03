import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:store_app/data/app_store.dart';
import 'package:store_app/data/invoice_pdf.dart';
import 'package:store_app/data/order_share.dart';
import 'package:store_app/models/filters.dart';
import 'package:store_app/models/money.dart';
import 'package:store_app/models/order.dart';
import 'package:store_app/models/product.dart';
import 'package:store_app/models/product_filter.dart';

import 'fakes/catalog_harness.dart';

void main() {
  final product = testProduct(price: 1, priceCurrency: MoneyCurrency.usd);

  DraftOrder sale({double? rate}) {
    return DraftOrder(
      id: 'o-usd',
      orderNumber: 'PED-9',
      customer: testCustomer(),
      lines: [
        OrderLine(
          product: product,
          variant: product.variants.first,
          quantity: 1,
          priceFrozen: rate != null,
          exchangeRate: rate,
        ),
      ],
    );
  }

  test('price filter compares the amount shown in the current view', () {
    bool match(
      ProductFilters filters, {
      MoneyCurrency view = MoneyCurrency.ars,
    }) {
      return matchesProductFilters(
        product: product,
        searchQuery: '',
        visibleCategories: const [ApparelCategory.remeras],
        visibleAudiences: const [],
        filters: filters,
        priceView: view,
        dollarRate: 1500,
      );
    }

    expect(match(const ProductFilters(minPrice: 1400, maxPrice: 1600)), isTrue);
    expect(match(const ProductFilters(minPrice: 1600)), isFalse);
    expect(
      match(
        const ProductFilters(minPrice: 1, maxPrice: 1),
        view: MoneyCurrency.usd,
      ),
      isTrue,
    );
    expect(
      match(const ProductFilters(minPrice: 2), view: MoneyCurrency.usd),
      isFalse,
    );
  });

  test('stock sort uses the shown price, not the typed number', () async {
    final store = AppStore();
    addTearDown(store.dispose);
    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: false);
    await store.upsertProduct(product);
    await store.upsertProduct(
      testProduct(id: 'ars', sku: 'ARS-1', name: 'Peso', price: 800),
    );
    store.setSort(StockSort.priceAsc);
    expect(store.filteredProducts.map((item) => item.id), ['ars', product.id]);

    store.applyFilters(const ProductFilters(minPrice: 1400));
    expect(store.filteredProducts.map((item) => item.id), [product.id]);

    store.applyDollarSettings(dollarRate: 1500, showPricesInDollars: true);
    store.applyFilters(const ProductFilters(minPrice: 1, maxPrice: 1));
    expect(store.filteredProducts.map((item) => item.id), [product.id]);
  });

  test('catalog text converts a dollar garment to pesos', () {
    final text = OrderShare.catalogMessage(sale(), dollarRate: 1500);
    expect(text, contains(r'$1.500,00'));
    expect(text, isNot(contains(r'US$')));
    expect(text, isNot(contains(r'$1,00')));
  });

  test('shared order keeps the frozen sale after the rate changes', () {
    final order = sale(rate: 1500);
    final pesos = OrderShare.message(
      order,
      view: MoneyCurrency.ars,
      dollarRate: 2000,
    );
    expect(pesos, contains(r'$1.500,00'));
    expect(pesos, isNot(contains(r'US$')));

    final dollars = OrderShare.message(
      order,
      view: MoneyCurrency.usd,
      dollarRate: 2000,
    );
    expect(dollars, contains(r'US$1'));
    expect(dollars, isNot(contains(r'$1.500,00')));
    expect(dollars, isNot(contains(r'$1,00')));
  });

  test('pdf uses the frozen amount in the selected view', () async {
    final order = DraftOrder(
      id: 'o-two',
      orderNumber: 'PED-10',
      customer: testCustomer(),
      lines: [
        OrderLine(
          product: product,
          variant: product.variants.first,
          quantity: 1,
          priceFrozen: true,
          exchangeRate: 1500,
        ),
        OrderLine(
          product: product,
          variant: product.variants.first,
          quantity: 1,
          priceFrozen: true,
          exchangeRate: 2000,
        ),
      ],
    );

    final pesos = _pdfText(await buildInvoicePdf(order, dollarRate: 2500));
    expect(pesos, contains('1.500,00'));
    expect(pesos, contains('2.000,00'));
    expect(pesos, isNot(contains('US')));

    final dollars = _pdfText(
      await buildInvoicePdf(order, view: MoneyCurrency.usd, dollarRate: 2500),
    );
    expect(dollars, contains(r'US$1'));
    expect(dollars, isNot(contains('1.500,00')));
  });
}

String _pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes, allowInvalid: true);
  final out = StringBuffer();
  var from = 0;
  while (true) {
    final startTag = raw.indexOf('stream', from);
    if (startTag < 0) break;
    var start = startTag + 6;
    if (start < raw.length && raw.codeUnitAt(start) == 13) start += 1;
    if (start < raw.length && raw.codeUnitAt(start) == 10) start += 1;
    final endTag = raw.indexOf('endstream', start);
    if (endTag < 0) break;
    var end = endTag;
    if (end > start && raw.codeUnitAt(end - 1) == 10) end -= 1;
    if (end > start && raw.codeUnitAt(end - 1) == 13) end -= 1;
    try {
      out.write(latin1.decode(zlib.decode(bytes.sublist(start, end))));
    } catch (_) {}
    from = endTag + 9;
  }
  return out.toString();
}
