import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/product.dart';
import '../theme/tokens.dart';

const _lineHeight = 22.0;

/// Cuadro compacto: cada talle de la prenda queda sobre su equivalente.
class ProductEquivalentSizes extends StatelessWidget {
  const ProductEquivalentSizes({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: AppColors.mutedText,
      fontWeight: FontWeight.w600,
    );
    final garmentStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final equivalentStyle = garmentStyle?.copyWith(color: AppColors.terracotta);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkMuted : AppColors.lightMuted,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Line('En prenda', labelStyle, Alignment.centerLeft),
                const SizedBox(height: 4),
                _Line('Equivalente', labelStyle, Alignment.centerLeft),
              ],
            ),
            const SizedBox(width: 12),
            for (final size in product.sizes)
              _PairColumn(
                garment: size,
                equivalent: product.equivalentSizeFor(size),
                garmentStyle: garmentStyle,
                equivalentStyle: equivalentStyle,
              ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, this.style, this.alignment);

  final String text;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _lineHeight,
      child: Align(
        alignment: alignment,
        child: Text(text, maxLines: 1, style: style),
      ),
    );
  }
}

class _PairColumn extends StatelessWidget {
  const _PairColumn({
    required this.garment,
    required this.equivalent,
    required this.garmentStyle,
    required this.equivalentStyle,
  });

  final String garment;
  final String equivalent;
  final TextStyle? garmentStyle;
  final TextStyle? equivalentStyle;

  @override
  Widget build(BuildContext context) {
    final width = math.max(
      36.0,
      math.max(_textWidth(garment, garmentStyle), _textWidth(equivalent, equivalentStyle)) +
          16,
    );
    return Semantics(
      label: 'Talle en prenda $garment, equivalente $equivalent',
      child: SizedBox(
        width: width,
        child: Column(
          children: [
            _Line(garment, garmentStyle, Alignment.center),
            const SizedBox(height: 4),
            _Line(equivalent, equivalentStyle, Alignment.center),
          ],
        ),
      ),
    );
  }
}

double _textWidth(String text, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
