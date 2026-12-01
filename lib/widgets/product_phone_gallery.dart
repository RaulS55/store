import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'product_image.dart';
import 'product_image_pager.dart';

const _aspectRatio = 1.15;
const _thumbSize = 72.0;
const _gap = 8.0;

/// Foto grande del detalle en celular, con las miniaturas a la derecha.
class ProductPhoneGallery extends StatelessWidget {
  const ProductPhoneGallery({
    super.key,
    required this.images,
    required this.index,
    required this.onIndex,
    this.thumbRailForSingle = false,
  });

  final List<String> images;
  final int index;
  final ValueChanged<int> onIndex;

  /// Con una sola foto el ancho queda completo, salvo que esto sea true.
  final bool thumbRailForSingle;

  bool get _showRail => images.length > 1 || thumbRailForSingle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final showRail = _showRail && width > _thumbSize + _gap;
        final pagerWidth = showRail ? width - _thumbSize - _gap : width;
        final pagerHeight = width / _aspectRatio;
        final pager = ProductImagePager(
          images: images,
          index: index,
          onIndex: onIndex,
          aspectRatio: pagerWidth / pagerHeight,
        );
        if (!showRail) return pager;

        final railExtent =
            images.length * _thumbSize + (images.length - 1) * _gap;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: pagerWidth,
              height: pagerHeight,
              child: Stack(
                children: [
                  pager,
                  if (images.length > 1)
                    Positioned(
                      left: 12,
                      right: 44,
                      bottom: 10,
                      child: IgnorePointer(
                        child: _GalleryDots(count: images.length, index: index),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              width: _thumbSize,
              height: pagerHeight,
              child: ListView.separated(
                padding: EdgeInsets.zero,
                primary: false,
                physics: railExtent > pagerHeight
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                itemCount: images.length,
                separatorBuilder: (_, _) => const SizedBox(height: _gap),
                itemBuilder: (context, i) {
                  return _GalleryThumb(
                    key: ValueKey('product-gallery-thumb-$i'),
                    path: images[i],
                    selected: i == index,
                    onTap: () => onIndex(i),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GalleryDots extends StatelessWidget {
  const _GalleryDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < count; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == index
                        ? AppColors.terracotta
                        : Colors.white.withValues(alpha: 0.55),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GalleryThumb extends StatelessWidget {
  const _GalleryThumb({
    super.key,
    required this.path,
    required this.selected,
    required this.onTap,
  });

  final String path;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: _thumbSize,
        height: _thumbSize,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.terracotta : AppColors.lightBorder,
            width: selected ? 2 : 1,
          ),
        ),
        child: ProductImage(
          path: path,
          fit: BoxFit.contain,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}
