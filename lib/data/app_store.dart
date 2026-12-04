import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/catalog_request.dart';
import '../models/company.dart';
import '../models/customer.dart';
import '../models/expense.dart';
import '../models/filters.dart';
import '../models/lot.dart';
import '../models/company_stats.dart';
import '../models/lot_stats.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/product_filter.dart';
import '../models/stock_layer.dart';
import '../models/record_source.dart';
import '../models/transport.dart';
import '../models/transport_split.dart';
import 'catalog_request_access.dart';
import 'customer_access.dart';
import 'expense_access.dart';
import 'formatters.dart';
import 'image_access.dart';
import 'image_compress.dart';
import 'lot_access.dart';
import 'money.dart';
import 'order_access.dart';
import 'product_access.dart';
import 'product_filter_host.dart';
import 'product_image_cache.dart';
import 'session_exception.dart';
import 'transport_access.dart';

enum SaveStockResult { saved, unchanged, insufficient }

enum ReopenOrderResult { reopened, unchanged, customerBusy }

class AppStore extends ChangeNotifier implements ProductFilterHost {
  @override
  bool get listsOutOfStock => true;

  @override
  bool get showsUnassignedLotFilter => true;

  AppStore({
    ProductAccess? products,
    CustomerAccess? customers,
    OrderAccess? orderAccess,
    LotAccess? lotAccess,
    TransportAccess? transportAccess,
    ExpenseAccess? expenseAccess,
    CatalogRequestAccess? catalogRequests,
    ImageAccess? images,
    ProductImageCache? imageCache,
    void Function(String message)? log,
  }) : _productAccess = products,
       _customerAccess = customers,
       _orderAccess = orderAccess,
       _lotAccess = lotAccess,
       _transportAccess = transportAccess,
       _expenseAccess = expenseAccess,
       _requestAccess = catalogRequests,
       _imageAccess = images,
       _imageCache = imageCache ?? ProductImageCache(),
       _log = log ?? debugPrint;

  final ProductAccess? _productAccess;
  final CustomerAccess? _customerAccess;
  final OrderAccess? _orderAccess;
  final LotAccess? _lotAccess;
  final TransportAccess? _transportAccess;
  final ExpenseAccess? _expenseAccess;
  final CatalogRequestAccess? _requestAccess;
  final ImageAccess? _imageAccess;
  final ProductImageCache _imageCache;
  final void Function(String message) _log;
  StreamSubscription<List<Product>>? _productsSub;
  StreamSubscription<List<Customer>>? _customersSub;
  StreamSubscription<List<DraftOrder>>? _ordersSub;
  StreamSubscription<List<Lot>>? _lotsSub;
  StreamSubscription<List<Transport>>? _transportsSub;
  StreamSubscription<List<Expense>>? _expensesSub;
  StreamSubscription<List<CatalogRequest>>? _requestsSub;
  String? _companyId;
  bool _watchLots = false;

  ThemeMode themeMode = ThemeMode.light;
  List<Product> _products = [];
  List<Customer> _customers = [];
  List<Lot> _lots = [];
  List<Transport> _transports = [];
  List<Expense> _expenses = [];
  final List<DraftOrder> orders = [];
  final List<DraftOrder> closedOrders = [];
  List<CatalogRequest> _catalogRequests = [];
  final _busyRequests = <String>{};

  String searchQuery = '';
  @override
  ApparelCategory? chipCategory;
  @override
  ApparelAudience? chipAudience;
  @override
  ProductFilters filters = const ProductFilters();
  StockViewMode viewMode = StockViewMode.cards;
  StockSort sort = StockSort.recent;
  int page = 0;
  int pageSize = 12;

  int _orderSeq = 0;
  int _draftSeq = 0;
  int _customerSeq = 0;
  int _lotSeq = 0;
  int _transportSeq = 0;
  int _expenseSeq = 0;
  String? activeOrderId;
  String? lastAddedOrderId;

  bool ivaEnabled = false;
  double ivaPercent = 21;
  bool includeProductCodeInInvoice = true;
  bool includeCustomerNameInInvoice = false;
  double senaAmount = 0;
  CompanyRubro rubro = CompanyRubro.ambos;
  double? dollarRate;
  bool showPricesInDollars = false;

  MoneyCurrency get _priceView => moneyView(
    showPricesInDollars: showPricesInDollars,
    dollarRate: dollarRate,
  );

  ProductImageCache get imageCache => _imageCache;

  List<Product> get products => List.unmodifiable(_products);
  List<Customer> get customers => List.unmodifiable(_customers);
  List<Lot> get lots => List.unmodifiable(_lots);
  List<Transport> get transports => List.unmodifiable(_transports);
  List<Expense> get expenses => List.unmodifiable(_expenses);

  List<CatalogRequest> get pendingCatalogRequests => [
    for (final request in _catalogRequests)
      if (request.isPending) request,
  ];

  List<CatalogRequest> get catalogRequests {
    final visible = [
      for (final request in _catalogRequests)
        if (!request.isDeleted) request,
    ];
    visible.sort((a, b) {
      final aTime = a.isPending ? a.createdAt : (a.resolvedAt ?? a.updatedAt);
      final bTime = b.isPending ? b.createdAt : (b.resolvedAt ?? b.updatedAt);
      return bTime.compareTo(aTime);
    });
    return List.unmodifiable(visible);
  }

  bool isCatalogRequestBusy(String requestId) =>
      _busyRequests.contains(requestId);

  List<ApparelCategory> get _predefinedCategories {
    switch (rubro) {
      case CompanyRubro.ropa:
        return ApparelCategory.forLine(ApparelLine.ropa);
      case CompanyRubro.calzado:
        return ApparelCategory.forLine(ApparelLine.calzado);
      case CompanyRubro.ambos:
        return ApparelCategory.values;
    }
  }

  @override
  List<ApparelCategory> get visibleCategories {
    return ApparelCategory.mergeVisible(
      predefined: _predefinedCategories,
      used: [
        for (final product in _products)
          if (product.category != null) product.category!,
      ],
    );
  }

  List<ApparelCategory> categoryChoices({ApparelCategory? current}) {
    final choices = ApparelCategory.mergeChoices(
      predefined: _predefinedCategories,
      used: usedCategories,
    );
    if (current == null || choices.contains(current)) return choices;
    return [...choices, current];
  }

  List<ApparelCategory> get usedCategories {
    final seen = <ApparelCategory>{};
    final list = <ApparelCategory>[];
    for (final product in _products) {
      final category = product.category;
      if (category == null || !seen.add(category)) continue;
      list.add(category);
    }
    list.sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  List<ApparelCategory> categorySuggestions({
    required String query,
    ApparelCategory? current,
  }) {
    final q = query.trim().toLowerCase();
    final pool = categoryChoices(current: current);
    final used = [
      for (final category in usedCategories)
        if (pool.contains(category)) category,
    ];
    if (q.isEmpty) return used;

    final result = <ApparelCategory>[];
    final seen = <ApparelCategory>{};
    for (final category in [...used, ...pool]) {
      final matches =
          category.label.toLowerCase().contains(q) ||
          category.name.toLowerCase().contains(q);
      if (matches && seen.add(category)) result.add(category);
    }
    final hasExact = result.any(
      (category) =>
          category.label.toLowerCase() == q || category.name.toLowerCase() == q,
    );
    if (!hasExact) {
      result.add(ApparelCategory.custom(query.trim()));
    }
    return result;
  }

  ApparelCategory? resolveCategory(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return null;
    final known = ApparelCategory.match(query);
    if (known != null) return known;
    for (final category in usedCategories) {
      if (category.label.toLowerCase() == query.toLowerCase()) return category;
    }
    return ApparelCategory.custom(query);
  }

  void bindCompany(String? companyId, {bool watchLots = false}) {
    final sameCompany = _companyId == companyId;
    if (sameCompany && _watchLots == watchLots) return;
    if (!sameCompany) {
      _productsSub?.cancel();
      _customersSub?.cancel();
      _ordersSub?.cancel();
      _lotsSub?.cancel();
      _transportsSub?.cancel();
      _expensesSub?.cancel();
      _requestsSub?.cancel();
      _productsSub = null;
      _customersSub = null;
      _ordersSub = null;
      _lotsSub = null;
      _transportsSub = null;
      _expensesSub = null;
      _requestsSub = null;
      _companyId = companyId;
      _products = [];
      _customers = [];
      _lots = [];
      _transports = [];
      _expenses = [];
      _catalogRequests = [];
      _busyRequests.clear();
      orders.clear();
      closedOrders.clear();
      activeOrderId = null;
      lastAddedOrderId = null;
      _orderSeq = 0;
      _draftSeq = 0;
      notifyListeners();
    } else if (_watchLots != watchLots) {
      _lotsSub?.cancel();
      _transportsSub?.cancel();
      _expensesSub?.cancel();
      _lotsSub = null;
      _transportsSub = null;
      _expensesSub = null;
      if (!watchLots) {
        _lots = [];
        _transports = [];
        _expenses = [];
        notifyListeners();
      }
    }
    _watchLots = watchLots;
    if (companyId == null) return;
    if (!sameCompany) {
      final productAccess = _productAccess;
      if (productAccess != null) {
        _productsSub = productAccess
            .watchProducts(companyId)
            .listen(
              (list) {
                _products = [
                  for (final product in list)
                    if (!product.isDeleted) product,
                ];
                unawaited(
                  _imageCache.prefetchProductImages(_products.take(24)),
                );
                notifyListeners();
              },
              onError: (Object error) {
                _log('Products watch failed: $error');
              },
            );
      }
      final customerAccess = _customerAccess;
      if (customerAccess != null) {
        _customersSub = customerAccess
            .watchCustomers(companyId)
            .listen(
              (list) {
                _customers = [
                  for (final customer in list)
                    if (!customer.isDeleted) customer,
                ];
                notifyListeners();
              },
              onError: (Object error) {
                _log('Customers watch failed: $error');
              },
            );
      }
      final orderAccess = _orderAccess;
      if (orderAccess != null) {
        _ordersSub = orderAccess
            .watchOrders(companyId)
            .listen(
              _setOrders,
              onError: (Object error) {
                _log('Orders watch failed: $error');
              },
            );
      }
      final requestAccess = _requestAccess;
      if (requestAccess != null) {
        _requestsSub = requestAccess
            .watchRequests(companyId)
            .listen(
              (list) {
                _catalogRequests = _mergeCatalogRequests(list);
                notifyListeners();
              },
              onError: (Object error) {
                _log('Catalog requests watch failed: $error');
              },
            );
      }
    }
    if (watchLots) {
      _subscribeLots(companyId);
      _subscribeTransports(companyId);
      _subscribeExpenses(companyId);
    }
  }

  void _subscribeLots(String companyId) {
    if (_lotsSub != null) return;
    final lotAccess = _lotAccess;
    if (lotAccess == null) return;
    _lotsSub = lotAccess
        .watchLots(companyId)
        .listen(
          (list) {
            _lots = [
              for (final lot in list)
                if (!lot.isDeleted) lot,
            ];
            notifyListeners();
          },
          onError: (Object error) {
            _log('Lots watch failed: $error');
          },
        );
  }

  void _subscribeTransports(String companyId) {
    if (_transportsSub != null) return;
    final transportAccess = _transportAccess;
    if (transportAccess == null) return;
    _transportsSub = transportAccess
        .watchTransports(companyId)
        .listen(
          (list) {
            _transports = [
              for (final transport in list)
                if (!transport.isDeleted) transport,
            ];
            notifyListeners();
          },
          onError: (Object error) {
            _log('Transports watch failed: $error');
          },
        );
  }

  void _subscribeExpenses(String companyId) {
    if (_expensesSub != null) return;
    final expenseAccess = _expenseAccess;
    if (expenseAccess == null) return;
    _expensesSub = expenseAccess
        .watchExpenses(companyId)
        .listen(
          (list) {
            _expenses = [
              for (final expense in list)
                if (!expense.isDeleted) expense,
            ];
            notifyListeners();
          },
          onError: (Object error) {
            _log('Expenses watch failed: $error');
          },
        );
  }

  void _setOrders(List<DraftOrder> list) {
    final open = [
      for (final order in list)
        if (!order.isDeleted && order.isActive) order,
    ];
    final closed = [
      for (final order in list)
        if (!order.isDeleted && order.isClosed) order,
    ];
    open.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    closed.sort((a, b) {
      final aDate = a.closedAt ?? a.createdAt;
      final bDate = b.closedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });
    orders
      ..clear()
      ..addAll(open);
    closedOrders
      ..clear()
      ..addAll(closed);
    _syncOrderSeq();
    if (activeOrderId != null &&
        !orders.any((order) => order.id == activeOrderId)) {
      activeOrderId = orders.isEmpty ? null : orders.first.id;
    }
    if (lastAddedOrderId != null &&
        !orders.any((order) => order.id == lastAddedOrderId)) {
      lastAddedOrderId = null;
    }
    notifyListeners();
  }

  void _syncOrderSeq() {
    var maxN = _orderSeq;
    for (final order in [...orders, ...closedOrders]) {
      final n = _orderNumberValue(order.orderNumber);
      if (n > maxN) maxN = n;
    }
    _orderSeq = maxN;
  }

  int _orderNumberValue(String orderNumber) {
    final match = RegExp(r'(\d+)$').firstMatch(orderNumber.trim());
    if (match == null) return 0;
    return int.tryParse(match.group(1)!) ?? 0;
  }

  int _nextOrderSeq() {
    _syncOrderSeq();
    _orderSeq += 1;
    return _orderSeq;
  }

  Future<void> _persistOrder(DraftOrder order) async {
    order.updatedAt = DateTime.now().toUtc();
    final companyId = _companyId;
    final access = _orderAccess;
    if (companyId == null || access == null) return;
    await access.saveOrder(companyId, order);
  }

  Product _stamp(Product product) {
    final now = DateTime.now().toUtc();
    final existing = productById(product.id);
    return product.copyWith(
      createdAt: existing?.createdAt ?? product.createdAt,
      updatedAt: now,
      deletedAt: existing?.deletedAt ?? product.deletedAt,
    );
  }

  Future<void> _persist(Product product) async {
    final companyId = _companyId;
    final access = _productAccess;
    if (companyId == null || access == null) return;
    await access.saveProduct(companyId, product);
  }

  Customer _stampCustomer(Customer customer) {
    final now = DateTime.now().toUtc();
    final existing = customerById(customer.id);
    return customer.copyWith(
      createdAt: existing?.createdAt ?? customer.createdAt,
      updatedAt: now,
      deletedAt: existing?.deletedAt ?? customer.deletedAt,
    );
  }

  Future<void> _persistCustomer(Customer customer) async {
    final companyId = _companyId;
    final access = _customerAccess;
    if (companyId == null || access == null) return;
    await access.saveCustomer(companyId, customer);
  }

  Lot _stampLot(Lot lot) {
    final now = DateTime.now().toUtc();
    final existing = lotById(lot.id);
    return lot.copyWith(
      createdAt: existing?.createdAt ?? lot.createdAt,
      updatedAt: now,
      deletedAt: existing?.deletedAt ?? lot.deletedAt,
    );
  }

  Future<void> _persistLot(Lot lot) async {
    final companyId = _companyId;
    final access = _lotAccess;
    if (companyId == null || access == null) return;
    await access.saveLot(companyId, lot);
  }

  Transport _stampTransport(Transport transport) {
    final now = DateTime.now().toUtc();
    final existing = transportById(transport.id);
    return transport.copyWith(
      createdAt: existing?.createdAt ?? transport.createdAt,
      updatedAt: now,
      deletedAt: existing?.deletedAt ?? transport.deletedAt,
    );
  }

  Future<void> _persistTransport(Transport transport) async {
    final companyId = _companyId;
    final access = _transportAccess;
    if (companyId == null || access == null) return;
    await access.saveTransport(companyId, transport);
  }

  Expense _stampExpense(Expense expense) {
    final now = DateTime.now().toUtc();
    final existing = expenseById(expense.id);
    return expense.copyWith(
      createdAt: existing?.createdAt ?? expense.createdAt,
      updatedAt: now,
      deletedAt: existing?.deletedAt ?? expense.deletedAt,
    );
  }

  Future<void> _persistExpense(Expense expense) async {
    final companyId = _companyId;
    final access = _expenseAccess;
    if (companyId == null || access == null) return;
    await access.saveExpense(companyId, expense);
  }

  void _syncCustomerInOrders(Customer customer) {
    for (final order in [...orders, ...closedOrders]) {
      if (order.customer.id == customer.id) {
        order.customer = customer;
        unawaited(_persistOrder(order));
      }
    }
  }

  DraftOrder? get activeOrder {
    if (activeOrderId == null) return null;
    for (final order in orders) {
      if (order.id == activeOrderId) return order;
    }
    return null;
  }

  DraftOrder? openOrderForCustomer(String customerId) {
    for (final order in orders) {
      if (order.customer.id == customerId) return order;
    }
    return null;
  }

  List<DraftOrder> get addTargetOrders {
    if (orders.isEmpty) return const [];
    final preferredId = lastAddedOrderId;
    if (preferredId == null) return List<DraftOrder>.unmodifiable(orders);
    DraftOrder? preferred;
    final rest = <DraftOrder>[];
    for (final order in orders) {
      if (order.id == preferredId) {
        preferred = order;
      } else {
        rest.add(order);
      }
    }
    if (preferred == null) return List<DraftOrder>.unmodifiable(orders);
    return [preferred, ...rest];
  }

  int get cartCount => orders.fold(0, (sum, order) => sum + order.itemCount);

  @override
  List<String> get allBrands => brandsOf(_products);

  List<String> brandSuggestions(String query) {
    final q = query.trim().toLowerCase();
    final used = allBrands;
    if (q.isEmpty) return used;
    return [
      for (final brand in used)
        if (brand.toLowerCase().contains(q)) brand,
    ];
  }

  String resolveBrand(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return '';
    for (final brand in allBrands) {
      if (brand.toLowerCase() == query.toLowerCase()) return brand;
    }
    return query;
  }

  @override
  List<ApparelAudience> get visibleAudiences => audiencesOf(_products);

  @override
  List<String> get allSizes => sizesOf(_products);

  @override
  List<SwatchColor> get allColors => colorsOf(_products);

  List<Product> get filteredProducts {
    var list = _products
        .where(
          (product) => matchesProductFilters(
            product: product,
            searchQuery: searchQuery,
            visibleCategories: visibleCategories,
            visibleAudiences: visibleAudiences,
            chipCategory: chipCategory,
            chipAudience: chipAudience,
            filters: filters,
            listOutOfStock: true,
            catalogSizes: allSizes,
            priceView: _priceView,
            dollarRate: dollarRate,
          ),
        )
        .toList();

    double shownPrice(Product product) {
      return product.sellingQuote.amountIn(
            _priceView,
            currentRate: dollarRate,
          ) ??
          product.sellingPrice;
    }

    list.sort((a, b) {
      switch (sort) {
        case StockSort.recent:
          return compareProductsByUpdate(a, b);
        case StockSort.name:
          return a.name.compareTo(b.name);
        case StockSort.priceAsc:
          return shownPrice(a).compareTo(shownPrice(b));
        case StockSort.priceDesc:
          return shownPrice(b).compareTo(shownPrice(a));
        case StockSort.stockAsc:
          return a.stock.compareTo(b.stock);
      }
    });
    return withOutOfStockLast(list, sizes: focusedSizes);
  }

  Set<String> get focusedSizes => sizeFocus(
    searchQuery: searchQuery,
    catalogSizes: allSizes,
    selectedSizes: filters.sizes,
  );

  int get filteredCount => filteredProducts.length;

  int get pageCount {
    final n = filteredCount;
    if (n == 0) return 1;
    return (n / pageSize).ceil();
  }

  List<Product> get pagedProducts {
    final all = filteredProducts;
    if (all.isEmpty) return const [];
    final start = (page * pageSize).clamp(0, all.length);
    final end = (start + pageSize).clamp(0, all.length);
    return all.sublist(start, end);
  }

  Product? productById(String id) {
    for (final product in _products) {
      if (product.id == id) return product;
    }
    return null;
  }

  bool isSkuInUse(String sku, {String? excludingProductId}) {
    final needle = sku.trim().toLowerCase();
    if (needle.isEmpty) return false;
    for (final product in _products) {
      if (product.isDeleted) continue;
      if (product.id == excludingProductId) continue;
      if (product.sku.trim().toLowerCase() == needle) return true;
    }
    return false;
  }

  Customer? customerById(String id) {
    for (final customer in _customers) {
      if (customer.id == id) return customer;
    }
    return null;
  }

  Lot? lotById(String id) {
    if (id.trim().isEmpty) return null;
    for (final lot in _lots) {
      if (lot.id == id) return lot;
    }
    return null;
  }

  List<Lot> lotSuggestions(String query, {bool? byWeight}) {
    final q = query.trim().toLowerCase();
    return [
      for (final lot in _lots)
        if (_matchesLotMeasure(lot, byWeight) &&
            (q.isEmpty || _lotMatchesQuery(lot, q)))
          lot,
    ];
  }

  Lot? resolveLot(String raw, {bool? byWeight}) {
    final query = raw.trim();
    if (query.isEmpty) return null;
    final q = query.toLowerCase();
    for (final lot in _lots) {
      if (!_matchesLotMeasure(lot, byWeight)) continue;
      if (lot.displayName.toLowerCase() == q) return lot;
    }
    for (final lot in _lots) {
      if (!_matchesLotMeasure(lot, byWeight)) continue;
      final name = lot.name.trim();
      if (name.isNotEmpty && name.toLowerCase() == q) return lot;
    }
    return null;
  }

  bool _matchesLotMeasure(Lot lot, bool? byWeight) {
    if (byWeight == null) return true;
    return lot.byWeight == byWeight;
  }

  bool _lotMatchesQuery(Lot lot, String q) {
    return lot.displayName.toLowerCase().contains(q) ||
        lot.name.toLowerCase().contains(q) ||
        lot.dateLabel.toLowerCase().contains(q);
  }

  Transport? transportById(String id) {
    if (id.trim().isEmpty) return null;
    for (final transport in _transports) {
      if (transport.id == id) return transport;
    }
    return null;
  }

  List<Transport> transportSuggestions(String query) {
    final q = query.trim().toLowerCase();
    return [
      for (final transport in _transports)
        if (q.isEmpty || _transportMatchesQuery(transport, q)) transport,
    ];
  }

  Transport? resolveTransport(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return null;
    final q = query.toLowerCase();
    for (final transport in _transports) {
      if (transport.displayName.toLowerCase() == q) return transport;
    }
    for (final transport in _transports) {
      final name = transport.name.trim();
      if (name.isNotEmpty && name.toLowerCase() == q) return transport;
    }
    return null;
  }

  bool _transportMatchesQuery(Transport transport, String q) {
    return transport.displayName.toLowerCase().contains(q) ||
        transport.name.toLowerCase().contains(q) ||
        transport.dateLabel.toLowerCase().contains(q);
  }

  List<Lot> lotsForTransport(String transportId) {
    final id = transportId.trim();
    if (id.isEmpty) return const [];
    return [
      for (final lot in _lots)
        if (lot.transportId == id) lot,
    ];
  }

  LotStats statsForLot(Lot lot, {bool countReservedAsSold = false}) {
    final view = moneyView(
      showPricesInDollars: showPricesInDollars,
      dollarRate: dollarRate,
    );
    return computeLotStats(
      lot: lot,
      products: _products,
      openOrders: orders,
      closedOrders: closedOrders,
      view: view,
      currentRate: dollarRate,
      countReservedAsSold: countReservedAsSold,
    );
  }

  CompanyStats statsForCompany({
    DateTime? from,
    DateTime? to,
    bool countReservedAsSold = false,
  }) {
    final view = moneyView(
      showPricesInDollars: showPricesInDollars,
      dollarRate: dollarRate,
    );
    return computeCompanyStats(
      products: _products,
      openOrders: orders,
      closedOrders: closedOrders,
      lots: _lots,
      expenses: _expenses,
      from: from,
      to: to,
      view: view,
      currentRate: dollarRate,
      countReservedAsSold: countReservedAsSold,
    );
  }

  DraftOrder? orderById(String id) {
    for (final order in orders) {
      if (order.id == id) return order;
    }
    for (final order in closedOrders) {
      if (order.id == id) return order;
    }
    return null;
  }

  List<DraftOrder> ordersForCustomer(String customerId) {
    final list = [
      ...orders.where((order) => order.customer.id == customerId),
      ...closedOrders.where((order) => order.customer.id == customerId),
    ];
    list.sort((a, b) {
      if (a.isClosed != b.isClosed) return a.isClosed ? 1 : -1;
      final aDate = a.closedAt ?? a.createdAt;
      final bDate = b.closedAt ?? b.createdAt;
      return bDate.compareTo(aDate);
    });
    return list;
  }

  void toggleTheme() {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    notifyListeners();
  }

  void setIvaEnabled(bool enabled) {
    if (ivaEnabled == enabled) return;
    ivaEnabled = enabled;
    _applyInvoiceSettingsToActiveOrders();
    notifyListeners();
  }

  void setIvaPercent(double percent) {
    final next = (percent.clamp(0, 100) * 100).round() / 100;
    if (ivaPercent == next) return;
    ivaPercent = next;
    _applyInvoiceSettingsToActiveOrders();
    notifyListeners();
  }

  void setIncludeProductCodeInInvoice(bool enabled) {
    if (includeProductCodeInInvoice == enabled) return;
    includeProductCodeInInvoice = enabled;
    _applyInvoiceSettingsToActiveOrders();
    notifyListeners();
  }

  void setIncludeCustomerNameInInvoice(bool enabled) {
    if (includeCustomerNameInInvoice == enabled) return;
    includeCustomerNameInInvoice = enabled;
    _applyInvoiceSettingsToActiveOrders();
    notifyListeners();
  }

  void setSenaAmount(double amount) {
    final next = _normalizeSena(amount);
    if (senaAmount == next) return;
    senaAmount = next;
    notifyListeners();
  }

  bool setOrderSena(
    String orderId,
    double amount, {
    MoneyCurrency currency = MoneyCurrency.ars,
  }) {
    final order = orderById(orderId);
    if (order == null || !order.isActive) return false;
    final next = _normalizeSena(amount);
    final nextCurrency = next > 0 ? currency : MoneyCurrency.ars;
    final double? nextRate;
    if (next <= 0) {
      nextRate = null;
    } else if (order.sena == next &&
        order.senaCurrency == nextCurrency &&
        order.senaExchangeRate != null) {
      nextRate = order.senaExchangeRate;
    } else {
      nextRate = dollarRate;
    }
    if (order.sena == next &&
        order.senaCurrency == nextCurrency &&
        order.senaExchangeRate == nextRate) {
      return true;
    }
    order.sena = next;
    order.senaCurrency = nextCurrency;
    order.senaExchangeRate = nextRate;
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  bool setOrderPayments(String orderId, List<OrderPayment> payments) {
    final order = orderById(orderId);
    if (order == null || !order.isActive) return false;
    final next = <OrderPayment>[
      for (final payment in payments)
        if (_normalizeSena(payment.amount) > 0)
          OrderPayment(
            amount: _normalizeSena(payment.amount),
            createdAt: payment.createdAt.toUtc(),
            currency: payment.currency,
            exchangeRate: payment.exchangeRate ?? dollarRate,
          ),
    ];
    if (_samePayments(order.payments, next)) return true;
    order.payments
      ..clear()
      ..addAll(next);
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  void applyDollarSettings({
    required double? dollarRate,
    required bool showPricesInDollars,
  }) {
    final rate = normalizeDollarRate(dollarRate);
    final show = showPricesInDollars && rate != null;
    if (this.dollarRate == rate && this.showPricesInDollars == show) return;
    this.dollarRate = rate;
    this.showPricesInDollars = show;
    notifyListeners();
  }

  void setRubro(CompanyRubro next) {
    if (rubro == next) return;
    rubro = next;
    final allowed = visibleCategories.toSet();
    if (chipCategory != null && !allowed.contains(chipCategory)) {
      chipCategory = null;
    }
    if (filters.categories.isNotEmpty) {
      filters = filters.copyWith(
        categories: filters.categories.intersection(allowed),
      );
    }
    page = 0;
    notifyListeners();
  }

  void _applyInvoiceSettingsToActiveOrders() {
    for (final order in [...orders]) {
      order.ivaEnabled = ivaEnabled;
      order.ivaPercent = ivaPercent;
      order.includeProductCodeInInvoice = includeProductCodeInInvoice;
      order.includeCustomerNameInInvoice = includeCustomerNameInInvoice;
      unawaited(_persistOrder(order));
    }
  }

  void setSearch(String value) {
    searchQuery = value;
    page = 0;
    notifyListeners();
  }

  void setChipCategory(ApparelCategory? category) {
    chipCategory = chipCategory == category ? null : category;
    page = 0;
    notifyListeners();
  }

  @override
  void selectChipCategory(ApparelCategory? category) {
    chipCategory = category;
    page = 0;
    notifyListeners();
  }

  @override
  void selectChipAudience(ApparelAudience? audience) {
    chipAudience = audience;
    page = 0;
    notifyListeners();
  }

  @override
  void applyFilters(ProductFilters next) {
    filters = next;
    page = 0;
    notifyListeners();
  }

  @override
  void clearFilters() {
    filters = const ProductFilters();
    chipCategory = null;
    chipAudience = null;
    searchQuery = '';
    page = 0;
    notifyListeners();
  }

  void setViewMode(StockViewMode mode) {
    viewMode = mode;
    pageSize = mode == StockViewMode.table ? 10 : 12;
    page = 0;
    notifyListeners();
  }

  void setSort(StockSort next) {
    sort = next;
    notifyListeners();
  }

  void setPage(int next) {
    page = next.clamp(0, pageCount - 1);
    notifyListeners();
  }

  Future<void> upsertProduct(Product product) async {
    final next = _stamp(product);
    final index = _products.indexWhere((p) => p.id == next.id);
    if (index >= 0) {
      _products[index] = next;
    } else {
      _products.insert(0, next);
    }
    notifyListeners();
    await _persist(next);
  }

  /// Points open reservations and unallocated lines of [productId] at [toLotId].
  /// Closed orders keep the lot they were sold with.
  Future<void> replaceOpenLot({
    required String productId,
    required String fromLotId,
    required String toLotId,
  }) async {
    final from = fromLotId.trim();
    final to = toLotId.trim();
    if (productId.trim().isEmpty || from.isEmpty || to.isEmpty || from == to) {
      return;
    }
    final changed = <DraftOrder>[];
    for (final order in orders) {
      if (!order.isActive || order.isDeleted) continue;
      if (_retargetOrderLot(
        order,
        productId: productId,
        fromLotId: from,
        toLotId: to,
      )) {
        changed.add(order);
      }
    }
    if (changed.isEmpty) return;
    notifyListeners();
    for (final order in changed) {
      await _persistOrder(order);
    }
  }

  Future<void> deleteProduct(String productId) async {
    final existing = productById(productId);
    if (existing == null) return;
    final next = _stamp(existing.copyWith(deletedAt: DateTime.now().toUtc()));
    await _persist(next);
    _products.removeWhere((product) => product.id == productId);
    for (final url in existing.images) {
      _imageCache.remove(url);
    }
    notifyListeners();
    final companyId = _companyId;
    final access = _imageAccess;
    if (companyId == null || access == null) return;
    try {
      await access.deleteProductImages(
        companyId: companyId,
        productId: productId,
      );
    } catch (error) {
      _log('Product images delete failed: $error');
    }
  }

  Future<CompressedImage> prepareProductImage(Uint8List bytes) async {
    _log('Image compress start originalBytes=${bytes.lengthInBytes}');
    final compressed = await compressProductImage(bytes);
    _log(
      imageUploadSizeLog(
        originalByteCount: compressed.originalByteCount,
        compressedByteCount: compressed.compressedByteCount,
      ),
    );
    return compressed;
  }

  Future<String> uploadProductImage({
    required String productId,
    required Uint8List bytes,
  }) async {
    final companyId = _companyId;
    final access = _imageAccess;
    if (companyId == null || access == null) {
      throw const ImageUploadException('No hay una empresa activa.');
    }
    final fileName = '${DateTime.now().microsecondsSinceEpoch}.jpg';
    final url = await access.uploadProductImage(
      companyId: companyId,
      productId: productId,
      fileName: fileName,
      bytes: bytes,
      contentType: 'image/jpeg',
    );
    unawaited(_imageCache.put(url, bytes));
    return url;
  }

  Future<String> uploadCompanyLogo({required Uint8List bytes}) async {
    final companyId = _companyId;
    final access = _imageAccess;
    if (companyId == null || access == null) {
      throw const ImageUploadException('No hay una empresa activa.');
    }
    final fileName = 'logo-${DateTime.now().microsecondsSinceEpoch}.jpg';
    final url = await access.uploadCompanyLogo(
      companyId: companyId,
      fileName: fileName,
      bytes: bytes,
      contentType: 'image/jpeg',
    );
    unawaited(_imageCache.put(url, bytes));
    return url;
  }

  Future<void> deleteCompanyLogo() async {
    final companyId = _companyId;
    final access = _imageAccess;
    if (companyId == null || access == null) return;
    try {
      await access.deleteCompanyLogo(companyId: companyId);
    } catch (error) {
      _log('Company logo delete failed: $error');
    }
  }

  Uint8List? cachedProductImage(String url) => _imageCache.peek(url);

  void updateVariantStock(
    String productId,
    String size,
    String color, {
    required int stock,
    bool notify = true,
  }) {
    final product = productById(productId);
    final variant = product?.variantFor(size, color);
    if (product == null || variant == null) return;
    final layers = product.layersOf(variant);
    var target = stock;
    if (target < 0) target = 0;
    if (target > 999999) target = 999999;
    final delta = target - StockLayers.quantityOf(layers);
    final List<StockLayer> next;
    if (delta > 0) {
      final lot = StockLayers.lastLotId(layers) ?? product.lotId.trim();
      next = StockLayers.receive(
        layers: layers,
        lotId: lot,
        quantity: delta,
        receivedAt: DateTime.now().toUtc(),
      );
    } else if (delta < 0) {
      next = StockLayers.consume(layers, -delta).layers;
    } else {
      next = layers;
    }
    _commitLayers(product, {variant.key: next}, notify: notify);
  }

  Future<bool> restockProduct({
    required String productId,
    String? lotId,
    required Map<String, int> quantities,
  }) async {
    final chosen = lotId?.trim() ?? '';
    final product = productById(productId);
    if (product == null) return false;
    final when = DateTime.now().toUtc();
    final layersByKey = <String, List<StockLayer>>{};
    var changed = false;
    for (final variant in product.variants) {
      final add = quantities[variant.key] ?? 0;
      if (add <= 0) continue;
      changed = true;
      final layers = product.layersOf(variant);
      final id = chosen.isNotEmpty
          ? chosen
          : (StockLayers.lastLotId(layers) ?? product.lotId.trim());
      layersByKey[variant.key] = StockLayers.receive(
        layers: layers,
        lotId: id,
        quantity: add,
        receivedAt: when,
      );
    }
    if (!changed) return false;
    _commitLayers(product, layersByKey);
    return true;
  }

  Future<bool> restockWeight({
    required String productId,
    required double addKg,
    String? lotId,
  }) async {
    final product = productById(productId);
    if (product == null || !product.byWeight || !addKg.isFinite || addKg <= 0) {
      return false;
    }
    final chosen = lotId?.trim() ?? '';
    if (chosen.isNotEmpty) {
      final lot = lotById(chosen);
      if (lot == null || !lot.byWeight) return false;
    }
    final next = _stamp(
      product.copyWith(
        weightKg: product.weightKg + addKg,
        lotId: chosen.isNotEmpty ? chosen : product.lotId,
      ),
    );
    final index = _products.indexWhere((item) => item.id == product.id);
    if (index < 0) return false;
    _products[index] = next;
    notifyListeners();
    await _persist(next);
    return true;
  }

  ProductVariant _materializeVariant(Product product, ProductVariant variant) {
    if (variant.layers.isNotEmpty) return variant;
    final layers = product.layersOf(variant);
    if (layers.isEmpty) return variant;
    return variant.copyWith(
      layers: layers,
      stock: StockLayers.quantityOf(layers),
    );
  }

  void _commitLayers(
    Product product,
    Map<String, List<StockLayer>> layersByKey, {
    bool notify = true,
  }) {
    final index = _products.indexWhere((item) => item.id == product.id);
    if (index < 0) return;
    final variants = [
      for (final variant in product.variants)
        if (layersByKey[variant.key] case final layers?)
          variant.copyWith(
            layers: layers,
            stock: StockLayers.quantityOf(layers),
          )
        else
          _materializeVariant(product, variant),
    ];
    final next = _stamp(
      product.copyWith(
        variants: variants,
        lotId: StockLayers.oldestLotId([
          for (final variant in variants) ...variant.layers,
        ]),
      ),
    );
    _products[index] = next;
    if (notify) notifyListeners();
    unawaited(_persist(next));
  }

  void setActiveOrder(String? id) {
    if (id != null && !orders.any((order) => order.id == id)) return;
    if (activeOrderId == id) return;
    activeOrderId = id;
    notifyListeners();
  }

  DraftOrder createOrder(Customer customer) {
    final existing = openOrderForCustomer(customer.id);
    if (existing != null) {
      if (activeOrderId != existing.id) {
        activeOrderId = existing.id;
        notifyListeners();
      }
      return existing;
    }
    final now = DateTime.now().toUtc();
    final order = DraftOrder(
      id: nextOrderId(),
      orderNumber: 'PED-${_nextOrderSeq()}',
      customer: customer,
      createdAt: now,
      updatedAt: now,
      ivaEnabled: ivaEnabled,
      ivaPercent: ivaPercent,
      includeProductCodeInInvoice: includeProductCodeInInvoice,
      includeCustomerNameInInvoice: includeCustomerNameInInvoice,
    );
    orders.insert(0, order);
    activeOrderId = order.id;
    notifyListeners();
    unawaited(_persistOrder(order));
    return order;
  }

  Future<Customer> addCustomer({
    required String name,
    String? phone,
    String? cuit,
    TaxCondition? taxCondition,
    String? address,
  }) async {
    final now = DateTime.now().toUtc();
    final customer = Customer(
      id: nextCustomerId(),
      name: name.trim(),
      phone: _blankToNull(phone),
      cuit: _blankToNull(cuit),
      taxCondition: taxCondition,
      address: _blankToNull(address),
      createdAt: now,
      updatedAt: now,
    );
    await upsertCustomer(customer);
    return customerById(customer.id) ?? customer;
  }

  Future<void> upsertCustomer(Customer customer) async {
    final next = _stampCustomer(customer);
    final index = _customers.indexWhere((item) => item.id == next.id);
    if (index >= 0) {
      _customers[index] = next;
    } else {
      _customers.insert(0, next);
    }
    _syncCustomerInOrders(next);
    notifyListeners();
    await _persistCustomer(next);
  }

  Future<void> deleteCustomer(String customerId) async {
    final existing = customerById(customerId);
    if (existing == null) return;
    final next = _stampCustomer(
      existing.copyWith(deletedAt: DateTime.now().toUtc()),
    );
    await _persistCustomer(next);
    _customers.removeWhere((customer) => customer.id == customerId);
    notifyListeners();
  }

  Future<void> upsertLot(Lot lot) async {
    final previous = lotById(lot.id);
    final next = _stampLot(lot);
    _putLot(next);
    notifyListeners();
    await _persistLot(next);
    await _syncTransportAfterLotChange(previous, next);
  }

  Future<void> deleteLot(String lotId) async {
    final existing = lotById(lotId);
    if (existing == null) return;
    final transportId = existing.transportId;
    final next = _stampLot(
      existing.copyWith(
        deletedAt: DateTime.now().toUtc(),
        transportId: '',
        transportExpense: 0,
      ),
    );
    await _persistLot(next);
    _lots.removeWhere((lot) => lot.id == lotId);
    notifyListeners();
    await _redistributeTransport(transportId);
  }

  Future<void> upsertTransport(Transport transport) async {
    final previous = transportById(transport.id);
    final next = _stampTransport(transport);
    _putTransport(next);
    notifyListeners();
    await _persistTransport(next);
    final expensesChanged =
        previous != null &&
        (previous.expenses != next.expenses ||
            previous.currency != next.currency ||
            previous.exchangeRate != next.exchangeRate);
    if (expensesChanged) await _redistributeTransport(next.id);
  }

  Future<void> deleteTransport(String transportId) async {
    final existing = transportById(transportId);
    if (existing == null) return;
    for (final lot in lotsForTransport(transportId)) {
      await _writeLot(lot.copyWith(transportId: '', transportExpense: 0));
    }
    final next = _stampTransport(
      existing.copyWith(deletedAt: DateTime.now().toUtc(), clearSplit: true),
    );
    await _persistTransport(next);
    _transports.removeWhere((transport) => transport.id == transportId);
    notifyListeners();
  }

  /// Guarda el modo y reparte. Devuelve false si el proporcional no aplica.
  Future<bool> distributeTransport(
    String transportId,
    TransportSplit split,
  ) async {
    final transport = transportById(transportId);
    if (transport == null) return false;
    final members = _membersForSplit(transportId);
    final result = _split(transport.copyWith(split: split), members);
    if (!result.applied) return false;
    final next = _stampTransport(transport.copyWith(split: split));
    _putTransport(next);
    notifyListeners();
    await _persistTransport(next);
    await _writeShares(result);
    return true;
  }

  Future<void> setTransportLots(String transportId, List<String> lotIds) async {
    final selected = {
      for (final id in lotIds)
        if (id.trim().isNotEmpty) id.trim(),
    };
    final touched = <String>{transportId};
    for (final lot in [..._lots]) {
      final chosen = selected.contains(lot.id);
      final onThis = lot.transportId == transportId;
      if (onThis && !chosen) {
        await _writeLot(lot.copyWith(transportId: '', transportExpense: 0));
      } else if (chosen && !onThis) {
        if (lot.transportId.isNotEmpty) touched.add(lot.transportId);
        await _writeLot(
          lot.copyWith(transportId: transportId, transportExpense: 0),
        );
      }
    }
    for (final id in touched) {
      await _redistributeTransport(id);
    }
  }

  void _putLot(Lot lot) {
    final index = _lots.indexWhere((item) => item.id == lot.id);
    if (index >= 0) {
      _lots[index] = lot;
    } else {
      _lots.insert(0, lot);
    }
  }

  void _putTransport(Transport transport) {
    final index = _transports.indexWhere((item) => item.id == transport.id);
    if (index >= 0) {
      _transports[index] = transport;
    } else {
      _transports.insert(0, transport);
    }
  }

  Future<void> _writeLot(Lot lot) async {
    final next = _stampLot(lot);
    _putLot(next);
    notifyListeners();
    await _persistLot(next);
  }

  Future<void> _syncTransportAfterLotChange(Lot? previous, Lot next) async {
    final oldId = previous?.transportId ?? '';
    final newId = next.transportId;
    final costChanged =
        previous != null &&
        (previous.cost != next.cost ||
            previous.costCurrency != next.costCurrency ||
            previous.costExchangeRate != next.costExchangeRate);
    if (oldId.isNotEmpty && (oldId != newId || costChanged)) {
      await _redistributeTransport(oldId);
    }
    if (newId.isNotEmpty && newId != oldId) {
      await _redistributeTransport(newId);
    }
  }

  Future<void> _redistributeTransport(String transportId) async {
    final transport = transportById(transportId);
    if (transport == null || transport.split == null) return;
    final result = _split(transport, _membersForSplit(transportId));
    if (!result.applied) return;
    await _writeShares(result);
  }

  List<Lot> _membersForSplit(String transportId) {
    final members = lotsForTransport(transportId);
    members.sort((a, b) => a.id.compareTo(b.id));
    return members;
  }

  TransportSplitResult _split(Transport transport, List<Lot> members) {
    return splitTransportExpenses(
      expenses: transport.expenses,
      currency: transport.currency,
      exchangeRate: transport.exchangeRate,
      split: transport.split,
      lots: members,
      currentRate: dollarRate,
    );
  }

  Future<void> _writeShares(TransportSplitResult result) async {
    final amounts = {
      for (final share in result.shares) share.lotId: share.amount,
    };
    for (final entry in amounts.entries) {
      final lot = lotById(entry.key);
      if (lot == null) continue;
      if ((lot.transportExpense - entry.value).abs() < 0.001) continue;
      await _writeLot(lot.copyWith(transportExpense: entry.value));
    }
  }

  Expense? expenseById(String id) {
    if (id.trim().isEmpty) return null;
    for (final expense in _expenses) {
      if (expense.id == id) return expense;
    }
    return null;
  }

  Future<void> upsertExpense(Expense expense) async {
    final next = _stampExpense(expense);
    final index = _expenses.indexWhere((item) => item.id == next.id);
    if (index >= 0) {
      _expenses[index] = next;
    } else {
      _expenses.insert(0, next);
    }
    notifyListeners();
    await _persistExpense(next);
  }

  Future<void> deleteExpense(String expenseId) async {
    final existing = expenseById(expenseId);
    if (existing == null) return;
    final next = _stampExpense(
      existing.copyWith(deletedAt: DateTime.now().toUtc()),
    );
    await _persistExpense(next);
    _expenses.removeWhere((expense) => expense.id == expenseId);
    notifyListeners();
  }

  String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  double _normalizeSena(double value) {
    if (!value.isFinite || value <= 0) return 0;
    return value;
  }

  bool _samePayments(List<OrderPayment> current, List<OrderPayment> next) {
    if (current.length != next.length) return false;
    for (var i = 0; i < current.length; i++) {
      if (current[i].amount != next[i].amount) return false;
      if (current[i].createdAt != next[i].createdAt) return false;
      if (current[i].currency != next[i].currency) return false;
      if (current[i].exchangeRate != next[i].exchangeRate) return false;
    }
    return true;
  }

  bool _sameMoney(double left, double right) => (left - right).abs() < 0.005;

  double _sellingBasis(OrderLine line, MoneyCurrency currency) {
    final source = line.priceFrozen
        ? line.product
        : (productById(line.product.id) ?? line.product);
    final rate = line.priceFrozen ? line.exchangeRate : dollarRate;
    return MoneyQuote(
          amount: source.sellingPrice,
          currency: source.priceCurrency,
          frozenRate: line.priceFrozen ? line.exchangeRate : null,
        ).amountIn(currency, currentRate: rate) ??
        source.sellingPrice;
  }

  OrderLine _pricedLine(
    OrderLine line,
    double? price, {
    required MoneyCurrency currency,
    required bool reserved,
  }) {
    final clearing =
        price == null || _sameMoney(price, _sellingBasis(line, currency));
    if (clearing) {
      if (reserved) {
        return line.copyWith(
          priceFrozen: true,
          exchangeRate: line.exchangeRate ?? dollarRate,
          clearUnitPriceOverride: true,
        );
      }
      return line.copyWith(
        priceFrozen: false,
        clearUnitPriceOverride: true,
        clearExchangeRate: true,
      );
    }
    final sameCurrency = currency == line.product.priceCurrency;
    return line.copyWith(
      unitPriceOverride: price,
      overrideCurrency: sameCurrency ? null : currency,
      clearOverrideCurrency: sameCurrency,
      priceFrozen: true,
      exchangeRate: line.priceFrozen ? line.exchangeRate : dollarRate,
    );
  }

  OrderLine _freezeReservedLine(OrderLine line) {
    if (line.priceFrozen) return line;
    final live = productById(line.product.id);
    return line.copyWith(
      product: line.hasCustomPrice ? line.product : (live ?? line.product),
      priceFrozen: true,
      exchangeRate: dollarRate,
    );
  }

  OrderLine _releaseLinePrice(OrderLine line) {
    if (line.hasCustomPrice ||
        (!line.priceFrozen && line.exchangeRate == null)) {
      return line;
    }
    return line.copyWith(priceFrozen: false, clearExchangeRate: true);
  }

  List<OrderLine> _linesAfterStock(
    DraftOrder order,
    Map<String, StockReservation> desired,
  ) {
    return [
      for (final line in order.lines)
        if ((desired[line.lineKey]?.quantity ?? 0) > 0)
          _freezeReservedLine(line)
        else
          _releaseLinePrice(line),
    ];
  }

  bool _priceSnapshotChanged(List<OrderLine> before, List<OrderLine> after) {
    if (before.length != after.length) return true;
    for (var i = 0; i < before.length; i++) {
      if (before[i].priceFrozen != after[i].priceFrozen) return true;
      if (before[i].exchangeRate != after[i].exchangeRate) return true;
      if (!identical(before[i].product, after[i].product) &&
          before[i].product.toMap().toString() !=
              after[i].product.toMap().toString()) {
        return true;
      }
    }
    return false;
  }

  Future<void> setCustomerPhone(String customerId, String phone) async {
    final nextPhone = _blankToNull(phone);
    final existing = customerById(customerId);
    if (existing == null) {
      for (final order in [...orders, ...closedOrders]) {
        if (order.customer.id == customerId) {
          order.customer = Customer(
            id: order.customer.id,
            name: order.customer.name,
            cuit: order.customer.cuit,
            taxCondition: order.customer.taxCondition,
            phone: nextPhone,
            address: order.customer.address,
            createdAt: order.customer.createdAt,
            updatedAt: DateTime.now().toUtc(),
            deletedAt: order.customer.deletedAt,
          );
          unawaited(_persistOrder(order));
        }
      }
      notifyListeners();
      return;
    }
    await upsertCustomer(
      Customer(
        id: existing.id,
        name: existing.name,
        cuit: existing.cuit,
        taxCondition: existing.taxCondition,
        phone: nextPhone,
        address: existing.address,
        createdAt: existing.createdAt,
        updatedAt: existing.updatedAt,
        deletedAt: existing.deletedAt,
      ),
    );
  }

  bool selectCustomer(String orderId, Customer customer) {
    final order = orderById(orderId);
    if (order == null || order.isClosed) return false;
    final existing = openOrderForCustomer(customer.id);
    if (existing != null && existing.id != orderId) return false;
    order.customer = customer;
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  int sellableStock({
    required String orderId,
    required String productId,
    required String size,
    required String color,
    int fallback = 0,
  }) {
    final live =
        productById(productId)?.variantFor(size, color)?.stock ?? fallback;
    final order = orderById(orderId);
    if (order == null) return live;
    return live + order.reservedQuantity(productId, size, color);
  }

  int lineSellableStock(String orderId, OrderLine line) {
    return sellableStock(
      orderId: orderId,
      productId: line.product.id,
      size: line.variant.size,
      color: line.variant.color,
      fallback: line.variant.stock,
    );
  }

  int lineQuantityCap(String orderId, OrderLine line) {
    final room = lineSellableStock(orderId, line);
    return room < line.quantity ? line.quantity : room;
  }

  bool addToOrder(
    Product product,
    ProductVariant variant, {
    int quantity = 1,
    String? orderId,
  }) {
    final order = orderById(orderId ?? activeOrderId ?? '');
    if (order == null || order.isClosed) return false;
    final available = sellableStock(
      orderId: order.id,
      productId: product.id,
      size: variant.size,
      color: variant.color,
      fallback: variant.stock,
    );
    if (available <= 0) return false;
    final index = order.lines.indexWhere(
      (l) => l.lineKey == '${product.id}::${variant.key}',
    );
    if (index >= 0) {
      final nextQty = (order.lines[index].quantity + quantity).clamp(
        1,
        available,
      );
      order.lines[index] = order.lines[index].copyWith(quantity: nextQty);
    } else {
      order.lines.add(
        OrderLine(
          product: product,
          variant: variant,
          quantity: quantity.clamp(1, available),
        ),
      );
    }
    order.status = OrderStatus.borrador;
    activeOrderId = order.id;
    lastAddedOrderId = order.id;
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  void setLineQty(String orderId, String lineKey, int quantity) {
    final order = orderById(orderId);
    if (order == null || order.isClosed) return;
    final index = order.lines.indexWhere((l) => l.lineKey == lineKey);
    if (index < 0) return;
    if (quantity <= 0) {
      order.lines.removeAt(index);
    } else {
      final line = order.lines[index];
      final max = lineQuantityCap(orderId, line);
      order.lines[index] = line.copyWith(quantity: quantity.clamp(1, max));
    }
    notifyListeners();
    unawaited(_persistOrder(order));
  }

  void setLineUnitPrice(
    String orderId,
    String lineKey,
    double? price, {
    MoneyCurrency currency = MoneyCurrency.ars,
  }) {
    final order = orderById(orderId);
    if (order == null || order.isClosed) return;
    final index = order.lines.indexWhere((l) => l.lineKey == lineKey);
    if (index < 0) return;
    final line = order.lines[index];
    if (price != null && (!price.isFinite || price < 0)) return;
    final reserved =
        (_mergedReservations(order.stockReservations)[lineKey]?.quantity ?? 0) >
        0;
    final next = _pricedLine(
      line,
      price,
      currency: currency,
      reserved: reserved,
    );
    order.lines[index] = next;
    notifyListeners();
    unawaited(_persistOrder(order));
  }

  void removeLine(String orderId, String lineKey) {
    final order = orderById(orderId);
    if (order == null || order.isClosed) return;
    order.lines.removeWhere((l) => l.lineKey == lineKey);
    notifyListeners();
    unawaited(_persistOrder(order));
  }

  SaveStockResult saveOrderStock(String orderId) {
    final order = orderById(orderId);
    if (order == null || !order.isActive) return SaveStockResult.unchanged;
    final desired = _reservationsFromLines(order);
    final reserved = _mergedReservations(order.stockReservations);
    if (_sameReservations(desired, reserved)) {
      final frozen = _linesAfterStock(order, desired);
      if (_priceSnapshotChanged(order.lines, frozen)) {
        order.lines
          ..clear()
          ..addAll(frozen);
        notifyListeners();
        unawaited(_persistOrder(order));
      }
      return SaveStockResult.unchanged;
    }

    final nextHolds = <StockReservation>[];
    final pending = <String, Map<String, List<StockLayer>>>{};
    final keys = {...desired.keys, ...reserved.keys};
    for (final key in keys) {
      final next = desired[key];
      final previous = reserved[key];
      final nextQty = next?.quantity ?? 0;
      final prevQty = previous?.quantity ?? 0;
      final delta = nextQty - prevQty;
      if (delta == 0) {
        if (previous != null && previous.quantity > 0) nextHolds.add(previous);
        continue;
      }
      final sample = next ?? previous!;
      final product = productById(sample.productId);
      final variant = product?.variantFor(sample.size, sample.color);
      if (product == null || variant == null) {
        if (delta > 0) return SaveStockResult.insufficient;
        continue;
      }
      final current =
          pending[product.id]?[variant.key] ?? product.layersOf(variant);
      if (delta > 0) {
        final consumed = StockLayers.consume(current, delta);
        if (consumed.shortage > 0) return SaveStockResult.insufficient;
        final prior = previous == null
            ? const <LotAllocation>[]
            : _knownAllocations(previous, product, order);
        pending.putIfAbsent(product.id, () => {})[variant.key] =
            consumed.layers;
        nextHolds.add(
          StockReservation(
            productId: sample.productId,
            size: sample.size,
            color: sample.color,
            quantity: nextQty,
            allocations: StockLayers.mergeAllocations([
              ...prior,
              ...consumed.taken,
            ]),
          ),
        );
      } else {
        final prior = _knownAllocations(previous!, product, order);
        final split = StockLayers.release(prior, -delta);
        pending.putIfAbsent(product.id, () => {})[variant.key] =
            StockLayers.restore(current, split.returned);
        if (nextQty > 0) {
          nextHolds.add(
            StockReservation(
              productId: sample.productId,
              size: sample.size,
              color: sample.color,
              quantity: nextQty,
              allocations: split.kept,
            ),
          );
        }
      }
    }

    for (final entry in pending.entries) {
      final product = productById(entry.key);
      if (product == null) continue;
      _commitLayers(product, entry.value, notify: false);
    }
    order.stockReservations = nextHolds;
    final frozen = _linesAfterStock(order, desired);
    order.lines
      ..clear()
      ..addAll(frozen);
    notifyListeners();
    unawaited(_persistOrder(order));
    return SaveStockResult.saved;
  }

  bool resetOrderStock(String orderId) {
    final order = orderById(orderId);
    if (order == null || !order.isActive) return false;
    if (order.stockReservations.isEmpty) return false;
    _returnReservedStock(order);
    final released = [for (final line in order.lines) _releaseLinePrice(line)];
    order.lines
      ..clear()
      ..addAll(released);
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  bool closeOrder(String orderId, {double? sena, MoneyCurrency? senaCurrency}) {
    final order = orderById(orderId);
    if (order == null || order.isClosed || order.lines.isEmpty) return false;
    if (saveOrderStock(orderId) == SaveStockResult.insufficient) return false;
    final next = _normalizeSena(sena ?? order.sena ?? 0);
    final currency = next > 0
        ? (senaCurrency ?? order.senaCurrency)
        : MoneyCurrency.ars;
    final changed =
        order.sena != next || (next > 0 && order.senaCurrency != currency);
    order.sena = next;
    if (next <= 0) {
      order.senaCurrency = MoneyCurrency.ars;
      order.senaExchangeRate = null;
    } else if (changed || order.senaExchangeRate == null) {
      order.senaCurrency = currency;
      order.senaExchangeRate = dollarRate;
    }
    order.status = OrderStatus.cerrado;
    order.closedAt = DateTime.now().toUtc();
    orders.removeWhere((item) => item.id == orderId);
    closedOrders.insert(0, order);
    if (activeOrderId == orderId) {
      activeOrderId = orders.isEmpty ? null : orders.first.id;
    }
    if (lastAddedOrderId == orderId) {
      lastAddedOrderId = null;
    }
    notifyListeners();
    unawaited(_persistOrder(order));
    return true;
  }

  ReopenOrderResult reopenOrder(String orderId) {
    final order = orderById(orderId);
    if (order == null || !order.isClosed) return ReopenOrderResult.unchanged;
    final existing = openOrderForCustomer(order.customer.id);
    if (existing != null) return ReopenOrderResult.customerBusy;
    order.status = OrderStatus.borrador;
    order.closedAt = null;
    closedOrders.removeWhere((item) => item.id == orderId);
    orders.insert(0, order);
    activeOrderId = order.id;
    notifyListeners();
    unawaited(_persistOrder(order));
    return ReopenOrderResult.reopened;
  }

  Future<bool> deleteOrder(String orderId) async {
    final order = orderById(orderId);
    if (order == null || order.isClosed || order.isDeleted) return false;
    final previousDeletedAt = order.deletedAt;
    final previousHolds = [
      for (final hold in order.stockReservations) hold.copyWith(),
    ];
    order.deletedAt = DateTime.now().toUtc();
    _returnReservedStock(order);
    try {
      await _persistOrder(order);
    } catch (_) {
      order.deletedAt = previousDeletedAt;
      _restoreReservedStock(order, previousHolds);
      rethrow;
    }
    orders.removeWhere((item) => item.id == orderId);
    if (activeOrderId == orderId) {
      activeOrderId = orders.isEmpty ? null : orders.first.id;
    }
    if (lastAddedOrderId == orderId) {
      lastAddedOrderId = null;
    }
    notifyListeners();
    return true;
  }

  Map<String, StockReservation> _reservationsFromLines(DraftOrder order) {
    final grouped = <String, StockReservation>{};
    for (final line in order.lines) {
      if (line.quantity <= 0) continue;
      final previous = grouped[line.lineKey];
      grouped[line.lineKey] = StockReservation(
        productId: line.product.id,
        size: line.variant.size,
        color: line.variant.color,
        quantity: (previous?.quantity ?? 0) + line.quantity,
      );
    }
    return grouped;
  }

  Map<String, StockReservation> _mergedReservations(
    List<StockReservation> holds,
  ) {
    final grouped = <String, StockReservation>{};
    for (final hold in holds) {
      if (hold.quantity <= 0 || hold.productId.isEmpty) continue;
      final previous = grouped[hold.key];
      grouped[hold.key] = StockReservation(
        productId: hold.productId,
        size: hold.size,
        color: hold.color,
        quantity: (previous?.quantity ?? 0) + hold.quantity,
        allocations: StockLayers.mergeAllocations([
          ...(previous == null
              ? const <LotAllocation>[]
              : previous.allocations),
          ...hold.allocations,
        ]),
      );
    }
    return grouped;
  }

  bool _sameReservations(
    Map<String, StockReservation> left,
    Map<String, StockReservation> right,
  ) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (right[entry.key]?.quantity != entry.value.quantity) return false;
    }
    return true;
  }

  bool _retargetOrderLot(
    DraftOrder order, {
    required String productId,
    required String fromLotId,
    required String toLotId,
  }) {
    var changed = false;
    final holds = <StockReservation>[];
    for (final hold in order.stockReservations) {
      if (hold.productId != productId) {
        holds.add(hold);
        continue;
      }
      var holdChanged = false;
      final allocations = <LotAllocation>[];
      for (final allocation in hold.allocations) {
        if (allocation.lotId == fromLotId) {
          holdChanged = true;
          allocations.add(allocation.copyWith(lotId: toLotId));
        } else {
          allocations.add(allocation);
        }
      }
      if (holdChanged) {
        changed = true;
        holds.add(
          hold.copyWith(allocations: StockLayers.mergeAllocations(allocations)),
        );
      } else {
        holds.add(hold);
      }
    }
    if (changed) order.stockReservations = holds;

    for (var i = 0; i < order.lines.length; i++) {
      final line = order.lines[i];
      if (line.product.id != productId) continue;
      if (_holdCoversLine(holds, line)) continue;
      if (!_lineUsesLot(line, fromLotId)) continue;
      order.lines[i] = line.copyWith(
        product: _retargetProductLot(line.product, fromLotId, toLotId),
      );
      changed = true;
    }
    return changed;
  }

  bool _holdCoversLine(List<StockReservation> holds, OrderLine line) {
    for (final hold in holds) {
      if (hold.key != line.lineKey) continue;
      return hold.allocations.any((allocation) => allocation.quantity > 0);
    }
    return false;
  }

  bool _lineUsesLot(OrderLine line, String lotId) {
    if (line.product.lotId.trim() == lotId) return true;
    for (final variant in line.product.variants) {
      for (final layer in variant.layers) {
        if (layer.quantity > 0 && layer.lotId == lotId) return true;
      }
    }
    return false;
  }

  Product _retargetProductLot(
    Product product,
    String fromLotId,
    String toLotId,
  ) {
    final variants = [
      for (final variant in product.variants)
        if (variant.layers.isEmpty)
          variant
        else
          variant.copyWith(
            layers: [
              for (final layer in variant.layers)
                if (layer.lotId == fromLotId)
                  layer.copyWith(lotId: toLotId)
                else
                  layer,
            ],
          ),
    ];
    return product.copyWith(
      variants: variants,
      lotId: product.lotId.trim() == fromLotId ? toLotId : product.lotId,
    );
  }

  List<LotAllocation> _knownAllocations(
    StockReservation hold,
    Product product,
    DraftOrder order,
  ) {
    final explicit = [
      for (final allocation in hold.allocations)
        if (allocation.quantity > 0) allocation,
    ];
    final covered = explicit.fold<int>(
      0,
      (sum, allocation) => sum + allocation.quantity,
    );
    if (covered >= hold.quantity) return explicit;
    OrderLine? line;
    for (final item in order.lines) {
      if (item.lineKey == hold.key) {
        line = item;
        break;
      }
    }
    final snapshot = line?.product.lotId.trim() ?? '';
    return StockLayers.mergeAllocations([
      ...explicit,
      LotAllocation(
        lotId: snapshot.isNotEmpty ? snapshot : product.persistedLotId,
        quantity: hold.quantity - covered,
        receivedAt: line?.product.createdAt ?? product.createdAt,
      ),
    ]);
  }

  void _returnReservedStock(DraftOrder order) {
    final pending = <String, Map<String, List<StockLayer>>>{};
    for (final hold in _mergedReservations(order.stockReservations).values) {
      final product = productById(hold.productId);
      final variant = product?.variantFor(hold.size, hold.color);
      if (product == null || variant == null) continue;
      final current =
          pending[product.id]?[variant.key] ?? product.layersOf(variant);
      pending.putIfAbsent(product.id, () => {})[variant.key] =
          StockLayers.restore(current, _knownAllocations(hold, product, order));
    }
    for (final entry in pending.entries) {
      final product = productById(entry.key);
      if (product == null) continue;
      _commitLayers(product, entry.value, notify: false);
    }
    order.stockReservations = [];
  }

  void _restoreReservedStock(DraftOrder order, List<StockReservation> holds) {
    order.stockReservations = holds;
    final pending = <String, Map<String, List<StockLayer>>>{};
    for (final hold in _mergedReservations(holds).values) {
      final product = productById(hold.productId);
      final variant = product?.variantFor(hold.size, hold.color);
      if (product == null || variant == null) continue;
      final current =
          pending[product.id]?[variant.key] ?? product.layersOf(variant);
      pending.putIfAbsent(
        product.id,
        () => {},
      )[variant.key] = StockLayers.removeAllocations(
        current,
        _knownAllocations(hold, product, order),
      );
    }
    for (final entry in pending.entries) {
      final product = productById(entry.key);
      if (product == null) continue;
      _commitLayers(product, entry.value, notify: false);
    }
    notifyListeners();
  }

  static final _generatedSku = RegExp(r'^MS-\d+$', caseSensitive: false);
  static final _trailingDigits = RegExp(r'^(.*?)(\d+)$');

  bool isGeneratedSku(String sku) => _generatedSku.hasMatch(sku.trim());

  String nextSku() {
    var n = 1;
    String candidate;
    do {
      candidate = 'MS-${n.toString().padLeft(4, '0')}';
      n += 1;
    } while (isSkuInUse(candidate));
    return candidate;
  }

  String suggestedSku() {
    Product? latest;
    for (final product in _products) {
      if (product.isDeleted) continue;
      if (latest == null || product.createdAt.isAfter(latest.createdAt)) {
        latest = product;
      }
    }
    final sku = latest?.sku.trim() ?? '';
    if (sku.isEmpty || isGeneratedSku(sku)) return nextSku();
    return nextSkuAfter(sku);
  }

  String nextSkuAfter(String sku) {
    final trimmed = sku.trim();
    final match = _trailingDigits.firstMatch(trimmed);
    if (match == null) {
      return _firstUnusedSku('$trimmed-');
    }
    final prefix = match.group(1)!;
    final digits = match.group(2)!;
    var n = int.parse(digits) + 1;
    String candidate;
    do {
      candidate = '$prefix${n.toString().padLeft(digits.length, '0')}';
      n += 1;
    } while (isSkuInUse(candidate));
    return candidate;
  }

  String _firstUnusedSku(String prefix) {
    var n = 1;
    String candidate;
    do {
      candidate = '$prefix$n';
      n += 1;
    } while (isSkuInUse(candidate));
    return candidate;
  }

  Future<DraftOrder> approveCatalogRequest(String requestId) async {
    if (_busyRequests.contains(requestId)) {
      throw const SessionException('Esa solicitud ya se está procesando.');
    }
    final companyId = _companyId;
    final access = _requestAccess;
    if (companyId == null || access == null) {
      throw const SessionException('No se pudo aprobar el pedido.');
    }
    final request =
        _catalogRequestById(requestId) ??
        await access.readRequest(companyId, requestId);
    if (request == null || !request.isPending) {
      throw const SessionException('Esa solicitud ya no está pendiente.');
    }
    if (request.lines.isEmpty) {
      throw const SessionException('La solicitud no tiene prendas.');
    }
    _busyRequests.add(requestId);
    notifyListeners();
    try {
      final now = DateTime.now().toUtc();
      final order = request.isAddition
          ? await _approveCatalogAddition(request, now)
          : await _approveNewCatalogOrder(request, now);
      final resolved = request.copyWith(
        status: CatalogRequestStatus.aprobado,
        orderId: order.id,
        orderNumber: order.orderNumber,
        customerId: order.customer.id,
        resolvedAt: now,
        updatedAt: now,
      );
      await access.updateRequest(companyId, request.id, {
        'status': CatalogRequestStatus.aprobado.name,
        'orderId': order.id,
        'orderNumber': order.orderNumber,
        'customerId': order.customer.id,
        'resolvedAt': now.toUtc().toIso8601String(),
        'updatedAt': now.toUtc().toIso8601String(),
      });
      _rememberCatalogRequest(resolved);
      return order;
    } catch (_) {
      await _restoreCatalogRequest(companyId, access, requestId);
      rethrow;
    } finally {
      _busyRequests.remove(requestId);
      notifyListeners();
    }
  }

  Future<void> rejectCatalogRequest(String requestId) async {
    if (_busyRequests.contains(requestId)) return;
    final companyId = _companyId;
    final access = _requestAccess;
    if (companyId == null || access == null) {
      throw const SessionException('No se pudo rechazar la solicitud.');
    }
    final request =
        _catalogRequestById(requestId) ??
        await access.readRequest(companyId, requestId);
    if (request == null || !request.isPending) {
      throw const SessionException('Esa solicitud ya no está pendiente.');
    }
    _busyRequests.add(requestId);
    notifyListeners();
    try {
      final now = DateTime.now().toUtc();
      final resolved = request.copyWith(
        status: CatalogRequestStatus.rechazado,
        resolvedAt: now,
        updatedAt: now,
      );
      await access.updateRequest(companyId, request.id, {
        'status': CatalogRequestStatus.rechazado.name,
        'resolvedAt': now.toUtc().toIso8601String(),
        'updatedAt': now.toUtc().toIso8601String(),
      });
      _rememberCatalogRequest(resolved);
    } catch (_) {
      await _restoreCatalogRequest(companyId, access, requestId);
      rethrow;
    } finally {
      _busyRequests.remove(requestId);
      notifyListeners();
    }
  }

  Future<void> _restoreCatalogRequest(
    String companyId,
    CatalogRequestAccess access,
    String requestId,
  ) async {
    try {
      final fresh = await access.readRequest(companyId, requestId);
      if (fresh != null) _rememberCatalogRequest(fresh);
    } catch (_) {}
  }

  CatalogRequest? _catalogRequestById(String requestId) {
    for (final request in _catalogRequests) {
      if (request.id == requestId) return request;
    }
    return null;
  }

  void _rememberCatalogRequest(CatalogRequest request) {
    if (request.isDeleted) return;
    final index = _catalogRequests.indexWhere((item) => item.id == request.id);
    if (index >= 0) {
      _catalogRequests[index] = request;
    } else {
      _catalogRequests = [request, ..._catalogRequests];
    }
  }

  List<CatalogRequest> _mergeCatalogRequests(List<CatalogRequest> incoming) {
    final current = {
      for (final request in _catalogRequests) request.id: request,
    };
    return [
      for (final request in incoming)
        if (!request.isDeleted)
          _preferCatalogRequest(current[request.id], request),
    ];
  }

  CatalogRequest _preferCatalogRequest(
    CatalogRequest? current,
    CatalogRequest incoming,
  ) {
    // A stale listener snapshot can arrive seconds later, still pending,
    // and put the accept/reject buttons back. Once this session resolved
    // the request, keep that decision.
    if (current != null && !current.isPending && incoming.isPending) {
      return current;
    }
    return incoming;
  }

  Future<DraftOrder> _approveNewCatalogOrder(
    CatalogRequest request,
    DateTime now,
  ) async {
    final customer = await _customerForCatalogRequest(request, now);
    final open = openOrderForCustomer(customer.id);
    if (open != null && open.isCatalog && open.isActive && !open.isDeleted) {
      return _saveCatalogLines(
        open,
        customer,
        OrderLine.mergeAdded(open.lines, request.lines),
        now,
      );
    }
    final orderId = nextOrderId();
    final shortId = orderId.length >= 8 ? orderId.substring(0, 8) : orderId;
    final order = DraftOrder(
      id: orderId,
      orderNumber: 'WEB-${shortId.toUpperCase()}',
      customer: customer,
      lines: OrderLine.sorted(request.lines),
      createdAt: now,
      updatedAt: now,
      ivaEnabled: false,
      includeCustomerNameInInvoice: includeCustomerNameInInvoice,
      source: RecordSource.catalog,
    );
    orders.insert(0, order);
    notifyListeners();
    await _persistOrder(order);
    return orderById(order.id) ?? order;
  }

  Future<DraftOrder> _approveCatalogAddition(
    CatalogRequest request,
    DateTime now,
  ) async {
    final orderId = request.targetOrderId;
    if (orderId == null || orderId.isEmpty) {
      throw const SessionException(
        'Esa solicitud no tiene un pedido para actualizar.',
      );
    }
    final existing = orderById(orderId);
    if (existing == null ||
        !existing.isCatalog ||
        !existing.isActive ||
        existing.isDeleted) {
      throw const SessionException('Ese pedido ya no se puede actualizar.');
    }
    final customer = await _customerForCatalogRequest(
      request,
      now,
      current: existing.customer,
    );
    return _saveCatalogLines(
      existing,
      customer,
      OrderLine.mergeAdded(existing.lines, request.lines),
      now,
    );
  }

  Future<DraftOrder> _saveCatalogLines(
    DraftOrder existing,
    Customer customer,
    List<OrderLine> lines,
    DateTime now,
  ) async {
    final next = DraftOrder(
      id: existing.id,
      orderNumber: existing.orderNumber,
      customer: customer,
      lines: lines,
      status: existing.status,
      stockReservations: existing.stockReservations,
      createdAt: existing.createdAt,
      updatedAt: now,
      closedAt: existing.closedAt,
      deletedAt: existing.deletedAt,
      ivaEnabled: existing.ivaEnabled,
      ivaPercent: existing.ivaPercent,
      includeProductCodeInInvoice: existing.includeProductCodeInInvoice,
      includeCustomerNameInInvoice: existing.includeCustomerNameInInvoice,
      sena: existing.sena,
      payments: existing.payments,
      source: existing.source,
    );
    final index = orders.indexWhere((order) => order.id == next.id);
    if (index >= 0) orders[index] = next;
    notifyListeners();
    await _persistOrder(next);
    return orderById(next.id) ?? next;
  }

  /// Same person when the base name and the phone match, with or without
  /// the `(Catalogo)` mark and ignoring phone formatting.
  Future<Customer> _customerForCatalogRequest(
    CatalogRequest request,
    DateTime now, {
    Customer? current,
  }) async {
    final phone = _blankToNull(request.customerPhone);
    final existing = current ?? _findCatalogPerson(request.customerName, phone);
    final nextName = _catalogOrderName(
      request.customerName,
      current: existing?.name,
    );
    if (existing == null) {
      final created = Customer(
        id: nextCustomerId(),
        name: nextName,
        phone: phone,
        createdAt: now,
        updatedAt: now,
        source: RecordSource.catalog,
      );
      await upsertCustomer(created);
      return customerById(created.id) ?? created;
    }
    final nextPhone = phone ?? _blankToNull(existing.phone);
    final nameChanged = existing.name.trim() != nextName;
    final phoneChanged =
        nextPhone != null && !_samePhone(nextPhone, existing.phone);
    if (!nameChanged && !phoneChanged) return existing;
    final updated = existing.copyWith(
      name: nextName,
      phone: phoneChanged ? nextPhone : existing.phone,
      updatedAt: now,
    );
    await upsertCustomer(updated);
    return customerById(updated.id) ?? updated;
  }

  String _catalogOrderName(String incoming, {String? current}) {
    if (current != null &&
        catalogBaseName(current).toLowerCase() ==
            catalogBaseName(incoming).toLowerCase()) {
      if (hasCatalogNameTag(current)) return current.trim();
      return catalogCustomerName(current);
    }
    return catalogCustomerName(incoming);
  }

  Customer? _findCatalogPerson(String name, String? phone) {
    if (catalogBaseName(name).length < 2 || _phoneKey(phone) == null) {
      return null;
    }
    final seen = <String>{};
    final matches = <Customer>[];
    void consider(Customer customer) {
      if (!seen.add(customer.id)) return;
      if (customer.isDeleted) return;
      if (catalogBaseName(customer.name).toLowerCase() !=
          catalogBaseName(name).toLowerCase()) {
        return;
      }
      if (!_samePhone(customer.phone, phone)) return;
      matches.add(customer);
    }

    for (final customer in _customers) {
      consider(customer);
    }
    for (final order in [...orders, ...closedOrders]) {
      consider(order.customer);
    }
    if (matches.isEmpty) return null;
    matches.sort((a, b) {
      final aCatalog = a.isCatalog || hasCatalogNameTag(a.name);
      final bCatalog = b.isCatalog || hasCatalogNameTag(b.name);
      if (aCatalog != bCatalog) return aCatalog ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return matches.first;
  }

  bool _samePhone(String? a, String? b) {
    final left = _phoneKey(a);
    final right = _phoneKey(b);
    return left != null && left == right;
  }

  String? _phoneKey(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final normalized = ArgentinePhone.normalize(trimmed);
    final digits = (normalized ?? trimmed).replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    if (digits.length >= 10) return digits.substring(digits.length - 10);
    return digits;
  }

  String nextProductId() {
    final companyId = _companyId;
    final access = _productAccess;
    if (companyId != null && access != null) {
      return access.nextProductId(companyId);
    }
    return 'p${DateTime.now().millisecondsSinceEpoch}';
  }

  String nextCustomerId() {
    final companyId = _companyId;
    final access = _customerAccess;
    if (companyId != null && access != null) {
      return access.nextCustomerId(companyId);
    }
    _customerSeq += 1;
    return 'c$_customerSeq';
  }

  String nextOrderId() {
    final companyId = _companyId;
    final access = _orderAccess;
    if (companyId != null && access != null) {
      return access.nextOrderId(companyId);
    }
    _draftSeq += 1;
    return 'o$_draftSeq';
  }

  String nextLotId() {
    final companyId = _companyId;
    final access = _lotAccess;
    if (companyId != null && access != null) {
      return access.nextLotId(companyId);
    }
    _lotSeq += 1;
    return 'l$_lotSeq';
  }

  String nextTransportId() {
    final companyId = _companyId;
    final access = _transportAccess;
    if (companyId != null && access != null) {
      return access.nextTransportId(companyId);
    }
    _transportSeq += 1;
    return 't$_transportSeq';
  }

  String nextExpenseId() {
    final companyId = _companyId;
    final access = _expenseAccess;
    if (companyId != null && access != null) {
      return access.nextExpenseId(companyId);
    }
    _expenseSeq += 1;
    return 'e$_expenseSeq';
  }

  @override
  void dispose() {
    _productsSub?.cancel();
    _customersSub?.cancel();
    _ordersSub?.cancel();
    _lotsSub?.cancel();
    _transportsSub?.cancel();
    _expensesSub?.cancel();
    _requestsSub?.cancel();
    super.dispose();
  }
}
