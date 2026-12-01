import 'package:flutter/foundation.dart';

import '../models/filters.dart';
import '../models/product.dart';

abstract class ProductFilterHost implements Listenable {
  bool get listsOutOfStock;
  bool get showsUnassignedLotFilter;

  ProductFilters get filters;
  ApparelCategory? get chipCategory;
  ApparelAudience? get chipAudience;
  List<ApparelCategory> get visibleCategories;
  List<ApparelAudience> get visibleAudiences;
  List<String> get allSizes;
  List<SwatchColor> get allColors;
  List<String> get allBrands;

  void applyFilters(ProductFilters next);
  void clearFilters();
  void selectChipCategory(ApparelCategory? category);
  void selectChipAudience(ApparelAudience? audience);
}

extension ProductFilterHostAudience on ProductFilterHost {
  bool get showAudienceFilter => visibleAudiences.length >= 2;
}
