import 'package:flutter/material.dart';

import '../../models/lot_stats.dart';
import '../../theme/tokens.dart';

/// Contador de prendas por talle. El total suma sin vender, reservadas y vendidas.
class LotSizeCounts extends StatelessWidget {
  const LotSizeCounts({super.key, required this.sizes});

  final List<LotSizeCount> sizes;

  @override
  Widget build(BuildContext context) {
    if (sizes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Por talle',
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        for (final size in sizes) ...[
          _SizeCountRow(count: size),
          if (size != sizes.last) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _SizeCountRow extends StatelessWidget {
  const _SizeCountRow({required this.count});

  final LotSizeCount count;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkElevated : AppColors.lightMuted,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: Text(
                count.label,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const Spacer(),
            Text(
              '${count.total}',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          count.detail,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.slate),
        ),
      ],
    );
  }
}
