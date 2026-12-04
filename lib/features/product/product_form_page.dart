import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/formatters.dart';
import '../../data/gallery_picker.dart';
import '../../data/image_compress.dart';
import '../../data/money.dart';
import '../../data/session_exception.dart';
import '../../data/session_store.dart';
import '../../models/company.dart';
import '../../models/lot.dart';
import '../../models/product.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/product_image.dart';
import '../../widgets/product_image_viewer.dart';
import '../lots/lot_sheets.dart';
import '../settings/dollar_rate_sheet.dart';
import 'product_actions.dart';
import 'variant_editor.dart';

class ProductFormPage extends StatefulWidget {
  const ProductFormPage({
    super.key,
    this.id,
    this.pickImages = pickGalleryImages,
  });

  final String? id;
  final Future<List<PickedImageFile>> Function({required int limit}) pickImages;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sku;
  late final TextEditingController _price;
  late final TextEditingController _salePrice;
  var _onSale = false;
  var _priceCurrency = MoneyCurrency.ars;
  late final VariantDraft _draft;
  ApparelCategory? _category;
  String _categoryQuery = '';
  String _brandQuery = '';
  ApparelAudience? _audience;
  String _lotQuery = '';
  String? _lotId;
  var _lotPickerVersion = 0;
  var _byWeight = false;
  var _hiddenFromCatalog = false;
  late final TextEditingController _weight;
  late final TextEditingController _pieces;
  late final TextEditingController _sizeRange;
  final List<_ProductImageDraft> _images = [];
  String? _error;
  late final String _productId;
  bool _saving = false;

  bool get isEditing => widget.id != null;

  @override
  void initState() {
    super.initState();
    final store = context.read<AppStore>();
    final existing = widget.id == null ? null : store.productById(widget.id!);
    _name = TextEditingController(text: existing?.name ?? '');
    _sku = TextEditingController(text: existing?.sku ?? store.suggestedSku());
    final currency = existing?.priceCurrency ?? MoneyCurrency.ars;
    _priceCurrency = currency;
    _price = TextEditingController(
      text: existing == null ? '' : _priceText(existing.price, currency),
    );
    _onSale = existing?.onSale ?? false;
    _salePrice = TextEditingController(
      text: existing != null && existing.onSale
          ? _priceText(existing.salePrice!, currency)
          : '',
    );
    _category = existing?.category;
    _categoryQuery = existing?.categoryLabel ?? '';
    _brandQuery = existing?.brand ?? '';
    _audience = existing?.audience;
    final existingLot = store.lotById(existing?.lotId ?? '');
    _lotQuery = existingLot?.displayName ?? '';
    _lotId = existingLot?.id;
    _byWeight = existing?.byWeight ?? false;
    _hiddenFromCatalog = existing?.hiddenFromCatalog ?? false;
    _weight = TextEditingController(
      text: existing != null && existing.byWeight
          ? KiloFormat.of(existing.weightKg)
          : '',
    );
    _pieces = TextEditingController(
      text: existing != null && existing.byWeight && existing.pieceCount > 0
          ? '${existing.pieceCount}'
          : '',
    );
    _sizeRange = TextEditingController(text: existing?.sizeRange ?? '');
    final weight = existing?.byWeight ?? false;
    _draft = VariantDraft(
      sizes: weight ? const [] : existing?.sizes,
      colors: weight ? const [] : existing?.colors,
      variants: weight ? const [] : existing?.variants,
      equivalentSizes: weight ? const {} : existing?.equivalentSizes,
    );
    if (existing != null) {
      _images.addAll([
        for (final image in existing.images) _ProductImageDraft.url(image),
      ]);
    }
    _productId = existing?.id ?? store.nextProductId();
  }

  @override
  void dispose() {
    _name.dispose();
    _sku.dispose();
    _price.dispose();
    _salePrice.dispose();
    _weight.dispose();
    _pieces.dispose();
    _sizeRange.dispose();
    super.dispose();
  }

  Future<void> _addImage() async {
    final remaining = maxProductImages - _images.length;
    if (remaining <= 0) {
      AppSnackBar.show(context, content: Text('Podés cargar hasta 3 fotos.'));
      return;
    }
    final files = await widget.pickImages(limit: remaining);
    if (!mounted || files.isEmpty) return;
    final added = <_ProductImageDraft>[];
    setState(() {
      _error = null;
      for (final file in files) {
        if (_images.length >= maxProductImages) break;
        if (file.bytes.isEmpty) {
          _error = 'El archivo de imagen está vacío.';
          continue;
        }
        if (file.bytes.lengthInBytes > maxOriginalImageBytes) {
          _error = 'La imagen supera los 10 MB.';
          continue;
        }
        final draft = _ProductImageDraft.pending(file.bytes);
        _images.add(draft);
        added.add(draft);
      }
    });
    for (final draft in added) {
      draft.compression = _compressDraft(draft);
    }
  }

  Future<void> _compressDraft(_ProductImageDraft draft) async {
    try {
      final compressed = await context.read<AppStore>().prepareProductImage(
        draft.bytes!,
      );
      if (!mounted || !_images.contains(draft)) return;
      setState(() {
        draft.bytes = compressed.bytes;
        draft.compressing = false;
      });
    } on ImageUploadException catch (error) {
      if (!mounted) return;
      setState(() {
        _images.remove(draft);
        _error = error.message;
      });
    } catch (error, stack) {
      debugPrint('Image compress failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() {
        _images.remove(draft);
        _error = 'No se pudo procesar la imagen.';
      });
    }
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Revisá los campos del formulario.');
      return;
    }
    final store = context.read<AppStore>();
    final sku = _sku.text.trim();
    if (store.isSkuInUse(sku, excludingProductId: _productId)) {
      setState(() => _error = 'Este SKU ya está en uso');
      return;
    }
    if (!_byWeight && _draft.variants.isEmpty) {
      setState(() => _error = 'Agregá al menos una variante talle × color.');
      return;
    }
    final kilos = _byWeight ? KiloFormat.parse(_weight.text) : null;
    if (_byWeight && kilos == null) {
      setState(() => _error = 'Ingresá los kilos');
      return;
    }
    final pieces = _byWeight ? int.tryParse(_pieces.text.trim()) : null;
    if (_byWeight && (pieces == null || pieces <= 0)) {
      setState(() => _error = 'Ingresá la cantidad');
      return;
    }
    final existing = widget.id == null ? null : store.productById(widget.id!);
    final now = DateTime.now().toUtc();
    final canAssignLot = context.read<SessionStore?>()?.canManageLots ?? false;
    if (_byWeight) {
      final chosen = canAssignLot ? _chosenLotId(store) : null;
      if (canAssignLot && _lotQuery.trim().isNotEmpty && chosen == null) {
        setState(() => _error = 'Elegí un lote por kilo');
        return;
      }
      if (chosen != null && store.lotById(chosen)?.byWeight != true) {
        setState(() => _error = 'Elegí un lote por kilo');
        return;
      }
      final assignment = Product.assignLots(
        previous: existing,
        variants: [
          ProductVariant(
            size: Product.pieceSize,
            color: Product.pieceColor,
            stock: pieces!,
          ),
        ],
        addedLotId: canAssignLot ? chosen : null,
        canAssignLot: canAssignLot,
        isEditing: isEditing,
        receivedAt: now,
      );
      if (assignment.lotChangeBlocked) {
        setState(
          () => _error =
              'Esta prenda tiene unidades en más de un lote. El lote no se cambió.',
        );
        return;
      }
      if (assignment.needsLot) {
        setState(() => _error = 'Elegí el lote de las unidades nuevas');
        return;
      }
      await _saveProduct(
        store: store,
        existing: existing,
        now: now,
        variants: assignment.variants,
        lotId: assignment.lotId,
        movedFromLotId: assignment.movedFromLotId,
        byWeight: true,
        weightKg: kilos!,
        sizeRange: _sizeRange.text.trim(),
      );
      return;
    }
    final assignment = Product.assignLots(
      previous: existing,
      variants: List.of(_draft.variants),
      addedLotId: canAssignLot ? _chosenLotId(store) : null,
      canAssignLot: canAssignLot,
      isEditing: isEditing,
      receivedAt: now,
    );
    if (assignment.lotChangeBlocked) {
      setState(
        () => _error =
            'Esta prenda tiene unidades en más de un lote. El lote no se cambió.',
      );
      return;
    }
    if (assignment.needsLot) {
      setState(() => _error = 'Elegí el lote de las unidades nuevas');
      return;
    }
    await _saveProduct(
      store: store,
      existing: existing,
      now: now,
      variants: assignment.variants,
      lotId: assignment.lotId,
      movedFromLotId: assignment.movedFromLotId,
    );
  }

  Future<void> _saveProduct({
    required AppStore store,
    required Product? existing,
    required DateTime now,
    required List<ProductVariant> variants,
    required String lotId,
    String? movedFromLotId,
    bool byWeight = false,
    double weightKg = 0,
    String sizeRange = '',
  }) async {
    setState(() => _saving = true);
    try {
      await Future.wait([
        for (final image in List<_ProductImageDraft>.of(_images))
          if (image.compression != null) image.compression!,
      ]);
      if (!mounted) return;
      if (_error != null) return;
      final urls = [
        for (final url in await Future.wait([
          for (final image in _images) _resolveImageUrl(store, image),
        ]))
          ?url,
      ];
      if (!mounted) return;
      final product = Product(
        id: _productId,
        name: _name.text.trim(),
        sku: _sku.text.trim(),
        category: store.resolveCategory(_categoryQuery),
        audience: _audience,
        brand: store.resolveBrand(_brandQuery),
        price: _parsePrice(_price.text)!,
        salePrice: _onSale ? _parsePrice(_salePrice.text) : null,
        priceCurrency: _priceCurrency,
        images: urls,
        variants: variants,
        equivalentSizes: byWeight ? const {} : _draft.storedEquivalentSizes,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        deletedAt: existing?.deletedAt,
        lotId: lotId,
        byWeight: byWeight,
        weightKg: weightKg,
        sizeRange: sizeRange,
        hiddenFromCatalog: _hiddenFromCatalog,
      );
      await store.upsertProduct(product);
      final fromLot = movedFromLotId;
      if (fromLot != null && fromLot != product.lotId) {
        await store.replaceOpenLot(
          productId: product.id,
          fromLotId: fromLot,
          toLotId: product.lotId,
        );
      }
      if (!mounted) return;
      AppSnackBar.show(
        context,
        content: Text(
          isEditing ? 'Prenda actualizada' : 'Prenda guardada en el catálogo',
        ),
      );
      context.go('/producto/${product.id}');
    } on ImageUploadException catch (error) {
      debugPrint('Image upload failed: $error');
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (error, stack) {
      debugPrint('Product save failed: $error');
      debugPrint('$stack');
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar la prenda.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _resolveImageUrl(
    AppStore store,
    _ProductImageDraft image,
  ) async {
    final url = image.url;
    if (url != null) return url;
    final bytes = image.bytes;
    if (bytes == null) return null;
    return store.uploadProductImage(productId: _productId, bytes: bytes);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppStore>();
    final wide = AppBreakpoints.isWide(context);
    final title = isEditing ? 'Editar prenda' : 'Nueva prenda';

    return SafeArea(
      child: Column(
        children: [
          _Header(
            title: title,
            subtitle: wide && !isEditing
                ? 'Completá los datos de la nueva prenda y sumala al catálogo.'
                : null,
            onSave: isEditing ? _save : null,
            saving: _saving,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.stockLow),
                ),
              ),
            ),
          Expanded(
            child: Form(key: _form, child: wide ? _wideBody() : _mobileBody()),
          ),
        ],
      ),
    );
  }

  Widget _stockEditor({required bool wide}) {
    final locked = isEditing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          key: const ValueKey('product-measure'),
          segments: const [
            ButtonSegment(value: false, label: Text('Por unidades')),
            ButtonSegment(value: true, label: Text('Por kilo')),
          ],
          selected: {_byWeight},
          onSelectionChanged: locked
              ? null
              : (selection) {
                  final next = selection.first;
                  if (next == _byWeight) return;
                  setState(() {
                    _byWeight = next;
                    _lotId = null;
                    _lotQuery = '';
                  });
                },
        ),
        if (locked) ...[
          const SizedBox(height: 8),
          Text(
            'El modo de esta prenda no se puede cambiar.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
          ),
        ],
        const SizedBox(height: 16),
        if (_byWeight) ...[
          TextFormField(
            key: const ValueKey('product-weight'),
            controller: _weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [KiloFormat.inputFormatter],
            decoration: const InputDecoration(
              labelText: 'Kilos',
              hintText: 'Ej. 12,5',
            ),
            validator: (value) {
              if (!_byWeight) return null;
              if (KiloFormat.parse(value ?? '') == null) {
                return 'Ingresá los kilos';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('product-piece-count'),
            controller: _pieces,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Cantidad',
              hintText: 'Ej. 24',
            ),
            validator: (value) {
              if (!_byWeight) return null;
              final count = int.tryParse((value ?? '').trim());
              if (count == null || count <= 0) return 'Ingresá la cantidad';
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('product-size-range'),
            controller: _sizeRange,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Rango de talles (opcional)',
              hintText: 'Ej. S - XXL',
            ),
          ),
        ] else
          VariantEditor(
            draft: _draft,
            wide: wide,
            baseSku: _sku.text.trim(),
            onChanged: () => setState(() {}),
          ),
      ],
    );
  }

  Widget _imagesEditor({required bool wide}) {
    return _ImagesEditor(
      images: _images,
      saving: _saving,
      onAdd: _saving ? null : _addImage,
      onRemove: _saving ? null : (i) => setState(() => _images.removeAt(i)),
      onReorder: _saving ? null : _reorderImages,
      wide: wide,
    );
  }

  void _reorderImages(int from, int to) {
    if (from == to || from < 0 || to < 0) return;
    if (from >= _images.length || to >= _images.length) return;
    setState(() {
      final image = _images.removeAt(from);
      _images.insert(to, image);
    });
  }

  Widget _mobileBody() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        _imagesEditor(wide: false),
        const SizedBox(height: 20),
        ..._fields(),
        const SizedBox(height: 8),
        _stockEditor(wide: false),
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const ValueKey('save-product'),
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_outline, size: 18),
          label: Text(_saving ? 'Guardando…' : 'Guardar prenda'),
        ),
        if (isEditing) _deleteButton(),
      ],
    );
  }

  Widget _wideBody() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _imagesEditor(wide: true)),
            const SizedBox(width: 32),
            Expanded(child: Column(children: [..._fields()])),
          ],
        ),
        const SizedBox(height: 24),
        _stockEditor(wide: true),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 220,
            child: FilledButton.icon(
              key: const ValueKey('save-product'),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_saving ? 'Guardando…' : 'Guardar prenda'),
            ),
          ),
        ),
        if (isEditing) _deleteButton(),
      ],
    );
  }

  Widget _deleteButton() {
    final existing = context.read<AppStore>().productById(_productId);
    if (existing == null || !canDeleteProduct(context)) {
      return const SizedBox.shrink();
    }
    return DeleteProductButton(product: existing, enabled: !_saving);
  }

  List<Widget> _fields() {
    return [
      _LabeledField(
        label: 'Nombre',
        required: true,
        icon: Icons.sell_outlined,
        child: TextFormField(
          controller: _name,
          decoration: const InputDecoration(hintText: 'Ej. Campera de cuero'),
          validator: _required,
        ),
      ),
      _LabeledField(
        label: 'SKU',
        required: true,
        child: TextFormField(
          key: const ValueKey('product-sku'),
          controller: _sku,
          decoration: InputDecoration(
            hintText: 'Ej. CJL-0255',
            suffixIcon: _sku.text.isEmpty
                ? const Icon(Icons.qr_code_2, color: AppColors.mutedText)
                : IconButton(
                    key: const ValueKey('clear-sku'),
                    tooltip: 'Limpiar SKU',
                    onPressed: () {
                      _sku.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: (_) => setState(() {}),
          validator: _skuValidator,
        ),
      ),
      _LabeledField(
        label: 'Categoría',
        child: Autocomplete<ApparelCategory>(
          initialValue: TextEditingValue(text: _categoryQuery),
          displayStringForOption: (category) => category.label,
          optionsBuilder: (value) {
            return context.read<AppStore>().categorySuggestions(
              query: value.text,
              current: _category,
            );
          },
          onSelected: (category) {
            setState(() {
              _category = category;
              _categoryQuery = category.label;
            });
          },
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextFormField(
              key: const ValueKey('product-category'),
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(hintText: 'Ej. Remeras'),
              onChanged: (value) {
                _categoryQuery = value;
                _category = ApparelCategory.resolve(value);
              },
              onFieldSubmitted: (_) => onFieldSubmitted(),
            );
          },
        ),
      ),
      _LabeledField(
        label: 'Público',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final audience in ApparelAudience.values)
              ChoiceChip(
                label: Text(audience.label),
                selected: _audience == audience,
                onSelected: (selected) {
                  setState(() => _audience = selected ? audience : null);
                },
              ),
          ],
        ),
      ),
      _LabeledField(
        label: 'Marca',
        child: Autocomplete<String>(
          initialValue: TextEditingValue(text: _brandQuery),
          optionsBuilder: (value) {
            return context.read<AppStore>().brandSuggestions(value.text);
          },
          onSelected: (brand) {
            _brandQuery = brand;
          },
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextFormField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(hintText: 'Ej. Urban Threads'),
              onChanged: (value) => _brandQuery = value,
              onFieldSubmitted: (_) => onFieldSubmitted(),
            );
          },
        ),
      ),
      _LabeledField(
        label: 'Precio de lista',
        required: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                key: ValueKey('product-price-$_priceCurrency'),
                controller: _price,
                keyboardType: _priceCurrency == MoneyCurrency.usd
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.number,
                inputFormatters: _priceInputs,
                decoration: InputDecoration(hintText: _priceHint),
                validator: _priceValidator,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const ValueKey('product-price-currency'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: AppColors.terracotta,
              ),
              onPressed: _saving ? null : () => unawaited(_toggleCurrency()),
              child: Text(_priceCurrency == MoneyCurrency.usd ? 'USD' : 'ARS'),
            ),
          ],
        ),
      ),
      SwitchListTile(
        value: _onSale,
        onChanged: (value) => setState(() => _onSale = value),
        title: const Text('En oferta'),
        contentPadding: EdgeInsets.zero,
        activeThumbColor: Colors.white,
        activeTrackColor: AppColors.terracotta,
      ),
      SwitchListTile(
        key: const ValueKey('hide-from-catalog'),
        value: _hiddenFromCatalog,
        onChanged: _saving
            ? null
            : (value) => setState(() => _hiddenFromCatalog = value),
        title: const Text('Ocultar en catálogo'),
        subtitle: const Text(
          'El cliente la ve sin stock. El stock del negocio no cambia.',
        ),
        contentPadding: EdgeInsets.zero,
        activeThumbColor: Colors.white,
        activeTrackColor: AppColors.terracotta,
      ),
      if (_onSale)
        _LabeledField(
          label: 'Precio de oferta',
          required: true,
          icon: Icons.local_offer_outlined,
          child: TextFormField(
            key: const ValueKey('product-sale-price'),
            controller: _salePrice,
            keyboardType: _priceCurrency == MoneyCurrency.usd
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.number,
            inputFormatters: _priceInputs,
            decoration: InputDecoration(hintText: _saleHint),
            validator: _salePriceValidator,
          ),
        ),
      if (context.watch<SessionStore?>()?.canManageLots ?? false) ...[
        _LabeledField(
          label: 'Lote',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Autocomplete<Lot>(
                  key: ValueKey(
                    'product-lot-field-$_byWeight-$_lotPickerVersion',
                  ),
                  initialValue: TextEditingValue(text: _lotQuery),
                  displayStringForOption: (lot) => lot.displayName,
                  optionsBuilder: (value) {
                    return context.read<AppStore>().lotSuggestions(
                      value.text,
                      byWeight: _byWeight,
                    );
                  },
                  onSelected: (lot) {
                    _lotQuery = lot.displayName;
                    _lotId = lot.id;
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) {
                        return TextFormField(
                          key: const ValueKey('product-lot'),
                          controller: controller,
                          focusNode: focusNode,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            hintText: _byWeight
                                ? 'Opcional. Solo lotes por kilo'
                                : isEditing
                                ? 'Opcional. Si no cambiás cantidades, reemplaza el lote actual'
                                : 'Opcional. Ej. Lote feria',
                          ),
                          onChanged: (value) => _rememberLotQuery(value),
                          onFieldSubmitted: (_) => onFieldSubmitted(),
                          validator: _lotValidator,
                        );
                      },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const ValueKey('add-product-lot'),
                tooltip: 'Nuevo lote',
                onPressed: _createLot,
                style: IconButton.styleFrom(
                  foregroundColor: AppColors.terracotta,
                  backgroundColor:
                      Theme.of(context).brightness == Brightness.dark
                      ? AppColors.terracotta.withValues(alpha: 0.16)
                      : AppColors.terracottaChip,
                  fixedSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                ),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (isEditing && _byWeight)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Si elegís otro lote por kilo, todo el peso pasa a ese lote.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
          ),
        if (isEditing && !_byWeight)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Si no cambiás las cantidades, el lote reemplaza el del stock actual. Si subís el stock, solo las unidades nuevas entran en el lote elegido. Si no elegís uno, las unidades nuevas entran en el lote más reciente. Bajar el stock descuenta el lote más viejo.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
            ),
          ),
      ],
    ];
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) return 'Campo obligatorio';
    return null;
  }

  String? _skuValidator(String? value) {
    final required = _required(value);
    if (required != null) return required;
    final store = context.read<AppStore>();
    if (store.isSkuInUse(value!.trim(), excludingProductId: _productId)) {
      return 'Este SKU ya está en uso';
    }
    return null;
  }

  List<TextInputFormatter> get _priceInputs =>
      _priceCurrency == MoneyCurrency.usd
      ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
      : [MoneyFormat.inputFormatter];

  String get _priceHint =>
      _priceCurrency == MoneyCurrency.usd ? 'Ej. 15,50' : 'Ej. 12.500';

  String get _saleHint =>
      _priceCurrency == MoneyCurrency.usd ? 'Ej. 9,90' : 'Ej. 9.900';

  String _priceText(double value, MoneyCurrency currency) {
    return currency == MoneyCurrency.usd
        ? formatDecimalAmount(value)
        : MoneyFormat.grouped(value);
  }

  double? _parsePrice(String raw) {
    if (_priceCurrency == MoneyCurrency.usd) return parseDollarRate(raw);
    return MoneyFormat.parse(raw);
  }

  String _convertText(
    String raw, {
    required MoneyCurrency from,
    required MoneyCurrency to,
    required double rate,
  }) {
    final parsed = from == MoneyCurrency.usd
        ? parseDollarRate(raw)
        : MoneyFormat.parse(raw);
    if (parsed == null) return raw;
    final converted = MoneyQuote(
      amount: parsed,
      currency: from,
    ).amountIn(to, currentRate: rate);
    if (converted == null) return raw;
    return _priceText(converted, to);
  }

  Future<double?> _rateForDollars() async {
    final store = context.read<AppStore>();
    SessionStore? session;
    try {
      session = context.read<SessionStore>();
    } on ProviderNotFoundException {
      session = null;
    }
    final stored = normalizeDollarRate(
      session?.company?.dollarRate ?? store.dollarRate,
    );
    if (stored != null) return stored;
    if (session != null && !session.canEditCompanySettings) {
      AppSnackBar.show(
        context,
        content: const Text('Cargá el valor del dólar en configuración.'),
      );
      return null;
    }
    final entered = await showDollarRateSheet(context);
    if (!mounted || entered == null) return null;
    final show =
        session?.company?.showPricesInDollars ?? store.showPricesInDollars;
    try {
      if (session != null) {
        await session.setCompanyDollar(
          dollarRate: entered,
          showPricesInDollars: show,
        );
      }
    } on SessionException catch (error) {
      if (!mounted) return null;
      AppSnackBar.show(context, content: Text(error.message));
      return null;
    }
    if (!mounted) return null;
    context.read<AppStore>().applyDollarSettings(
      dollarRate: entered,
      showPricesInDollars: show,
    );
    return entered;
  }

  Future<void> _toggleCurrency() async {
    final next = _priceCurrency == MoneyCurrency.usd
        ? MoneyCurrency.ars
        : MoneyCurrency.usd;
    final rate = await _rateForDollars();
    if (!mounted || rate == null) return;
    setState(() {
      _price.text = _convertText(
        _price.text,
        from: _priceCurrency,
        to: next,
        rate: rate,
      );
      if (_salePrice.text.trim().isNotEmpty) {
        _salePrice.text = _convertText(
          _salePrice.text,
          from: _priceCurrency,
          to: next,
          rate: rate,
        );
      }
      _priceCurrency = next;
    });
  }

  String? _priceValidator(String? value) {
    final required = _required(value);
    if (required != null) return required;
    if (_parsePrice(value!) == null) {
      return 'Ingresá un número';
    }
    return null;
  }

  String? _salePriceValidator(String? value) {
    if (!_onSale) return null;
    final required = _required(value);
    if (required != null) return required;
    final sale = _parsePrice(value!);
    if (sale == null) return 'Ingresá un número';
    final list = _parsePrice(_price.text);
    if (list == null) return 'Primero ingresá el precio de lista';
    if (sale <= 0 || sale >= list) {
      return 'Tiene que ser menor al precio de lista';
    }
    return null;
  }

  Future<void> _createLot() async {
    final created = await showLotForm(
      context,
      byWeight: _byWeight,
      lockMeasure: true,
    );
    if (!mounted || created == null) return;
    if (created.byWeight != _byWeight) {
      AppSnackBar.show(
        context,
        content: const Text(
          'El lote se guardó, pero no coincide con el modo de la prenda.',
        ),
      );
      return;
    }
    setState(() {
      _lotId = created.id;
      _lotQuery = created.displayName;
      _lotPickerVersion++;
    });
  }

  void _rememberLotQuery(String value) {
    _lotQuery = value;
    final store = context.read<AppStore>();
    final selected = _lotId == null ? null : store.lotById(_lotId!);
    if (selected != null &&
        selected.byWeight == _byWeight &&
        selected.displayName.toLowerCase() == value.trim().toLowerCase()) {
      return;
    }
    _lotId = store.resolveLot(value, byWeight: _byWeight)?.id;
  }

  String? _chosenLotId(AppStore store) {
    final query = _lotQuery.trim();
    if (query.isEmpty) return null;
    final selected = _lotId == null ? null : store.lotById(_lotId!);
    if (selected != null &&
        selected.byWeight == _byWeight &&
        (selected.displayName.toLowerCase() == query.toLowerCase() ||
            (selected.name.trim().isNotEmpty &&
                selected.name.trim().toLowerCase() == query.toLowerCase()))) {
      return selected.id;
    }
    return store.resolveLot(query, byWeight: _byWeight)?.id;
  }

  String? _lotValidator(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    if (context.read<AppStore>().resolveLot(value, byWeight: _byWeight) ==
        null) {
      return _byWeight ? 'Elegí un lote por kilo' : 'Elegí un lote de la lista';
    }
    return null;
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    this.subtitle,
    this.onSave,
    this.saving = false,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          children: [
            IconButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
                    ),
                ],
              ),
            ),
            if (onSave != null)
              TextButton(
                key: const ValueKey('save-product-appbar'),
                onPressed: saving ? null : onSave,
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Guardar prenda'),
              )
            else
              const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
    this.icon,
    this.required = false,
  });

  final String label;
  final Widget child;
  final IconData? icon;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: label,
              children: [
                if (required)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: AppColors.terracotta),
                  ),
              ],
            ),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          icon == null
              ? child
              : Stack(
                  alignment: Alignment.centerRight,
                  children: [
                    child,
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Icon(icon, size: 18, color: AppColors.mutedText),
                    ),
                  ],
                ),
        ],
      ),
    );
  }
}

class _ProductImageDraft {
  _ProductImageDraft.url(this.url)
    : bytes = null,
      compressing = false,
      id = url!;

  _ProductImageDraft.pending(this.bytes)
    : url = null,
      compressing = true,
      id =
          'pending-${identityHashCode(bytes)}-${DateTime.now().microsecondsSinceEpoch}';

  final String id;
  final String? url;
  Uint8List? bytes;
  Future<void>? compression;
  bool compressing;
}

class _ImagesEditor extends StatelessWidget {
  const _ImagesEditor({
    required this.images,
    required this.onRemove,
    this.onAdd,
    this.onReorder,
    this.saving = false,
    this.wide = false,
  });

  final List<_ProductImageDraft> images;
  final VoidCallback? onAdd;
  final ValueChanged<int>? onRemove;
  final void Function(int from, int to)? onReorder;
  final bool saving;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          wide ? 'Imágenes de la prenda' : 'Fotos de la prenda',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          images.length > 1
              ? (wide
                    ? 'Arrastrá las fotos para ordenarlas. La primera es la portada (máx. 3).'
                    : 'Mantené presionada una foto y arrastrala para ordenar. La primera es la portada.')
              : (wide
                    ? 'Arrastrá o hacé clic para elegir imágenes (máx. 3)'
                    : 'Agregá hasta 3 imágenes'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.mutedText),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < images.length; i++)
              _SortableProductImage(
                key: ValueKey('product-image-tile-${images[i].id}'),
                index: i,
                image: images[i],
                images: images,
                canReorder: onReorder != null && images.length > 1,
                immediateDrag: wide,
                onRemove: onRemove,
                onReorder: onReorder,
              ),
            _AddImageTile(onAdd: onAdd, saving: saving, wide: wide),
          ],
        ),
      ],
    );
  }
}

class _SortableProductImage extends StatelessWidget {
  const _SortableProductImage({
    super.key,
    required this.index,
    required this.image,
    required this.images,
    required this.canReorder,
    required this.immediateDrag,
    required this.onRemove,
    required this.onReorder,
  });

  final int index;
  final _ProductImageDraft image;
  final List<_ProductImageDraft> images;
  final bool canReorder;
  final bool immediateDrag;
  final ValueChanged<int>? onRemove;
  final void Function(int from, int to)? onReorder;

  @override
  Widget build(BuildContext context) {
    final tile = _imageTile(context);
    if (!canReorder) return tile;
    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) => onReorder?.call(details.data, index),
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        final highlighted = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: hovering
                ? Border.all(color: AppColors.terracotta, width: 2)
                : null,
          ),
          child: tile,
        );
        final feedback = Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(AppRadii.md),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 88,
            height: 88,
            child: ProductImage(
              path: image.url ?? '',
              bytes: image.bytes,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
          ),
        );
        final placeholder = Opacity(opacity: 0.35, child: tile);
        if (immediateDrag) {
          return Draggable<int>(
            data: index,
            feedback: feedback,
            childWhenDragging: placeholder,
            maxSimultaneousDrags: 1,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: highlighted,
            ),
          );
        }
        return LongPressDraggable<int>(
          data: index,
          feedback: feedback,
          childWhenDragging: placeholder,
          maxSimultaneousDrags: 1,
          child: highlighted,
        );
      },
    );
  }

  Widget _imageTile(BuildContext context) {
    return SizedBox(
      width: 88,
      height: 88,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => showProductImageViewer(
                  context: context,
                  images: [
                    for (final item in images)
                      ProductImageEntry(
                        path: item.url ?? '',
                        bytes: item.bytes,
                      ),
                  ],
                  initialIndex: index,
                ),
                child: ProductImage(
                  path: image.url ?? '',
                  bytes: image.bytes,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
              ),
            ),
            if (image.compressing)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x66000000),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            if (index == 0)
              const Positioned(left: 4, bottom: 4, child: _CoverBadge()),
            Positioned(
              top: 4,
              right: 4,
              child: InkWell(
                onTap: () => onRemove?.call(index),
                child: const CircleAvatar(
                  radius: 10,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.close, size: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverBadge extends StatelessWidget {
  const _CoverBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.terracotta,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: const Text(
        'Portada',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AddImageTile extends StatelessWidget {
  const _AddImageTile({
    required this.onAdd,
    required this.saving,
    required this.wide,
  });

  final VoidCallback? onAdd;
  final bool saving;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark
          ? AppColors.terracotta.withValues(alpha: 0.08)
          : AppColors.terracottaChip,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        side: BorderSide(color: AppColors.terracotta.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onAdd,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: SizedBox(
          width: wide ? double.infinity : 88,
          height: wide ? 120 : 88,
          child: saving
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : wide
              ? const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      color: AppColors.terracotta,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Agregar foto (máx. 3)',
                      style: TextStyle(color: AppColors.terracotta),
                    ),
                    Text(
                      'JPEG, PNG o WEBP hasta 10 MB.',
                      style: TextStyle(
                        color: AppColors.mutedText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                )
              : const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, color: AppColors.terracotta),
                    Text(
                      'Agregar',
                      style: TextStyle(
                        color: AppColors.terracotta,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
