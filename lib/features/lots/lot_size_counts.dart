import 'package:flutter/material.dart';

import '../../data/formatters.dart';
import '../../theme/tokens.dart';

/// Una fila de la tabla de talles o de categorías.
class LotShareRow {
  const LotShareRow({
    required this.label,
    required this.available,
    required this.reserved,
    required this.sold,
  });

  final String label;
  final int available;
  final int reserved;
  final int sold;

  int get total => available + reserved + sold;
}

enum _ShareColumn { label, available, reserved, sold, total, percent }

/// Tabla de prendas por talle o por categoría.
class LotShareTable extends StatefulWidget {
  const LotShareTable({
    super.key,
    required this.column,
    required this.rows,
    required this.tableKey,
    this.onRowTap,
  });

  final String column;
  final List<LotShareRow> rows;
  final Key tableKey;
  final ValueChanged<LotShareRow>? onRowTap;

  @override
  State<LotShareTable> createState() => _LotShareTableState();
}

class _LotShareTableState extends State<LotShareTable> {
  _ShareColumn? _sort;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    if (rows.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final headerBg = isDark ? AppColors.darkElevated : AppColors.lightMuted;
    final garments = rows.fold<int>(0, (sum, row) => sum + row.total);
    final visible = _sorted(rows);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        key: widget.tableKey,
        border: TableBorder.all(color: borderColor),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: const {
          0: FlexColumnWidth(1.4),
          1: FlexColumnWidth(1.25),
          2: FlexColumnWidth(1.35),
          3: FlexColumnWidth(1.15),
          4: FlexColumnWidth(0.85),
          5: FlexColumnWidth(0.8),
        },
        children: [
          TableRow(
            decoration: BoxDecoration(color: headerBg),
            children: [
              _header(context, widget.column, _ShareColumn.label),
              _header(
                context,
                'Sin vender',
                _ShareColumn.available,
                color: AppColors.terracotta,
              ),
              _header(
                context,
                'Reservadas',
                _ShareColumn.reserved,
                color: AppColors.warning,
              ),
              _header(
                context,
                'Vendidas',
                _ShareColumn.sold,
                color: AppColors.stockOk,
              ),
              _header(context, 'Total', _ShareColumn.total),
              _header(context, '%', _ShareColumn.percent),
            ],
          ),
          for (final row in visible)
            TableRow(children: _rowCells(context, row, garments)),
        ],
      ),
    );
  }

  void _toggle(_ShareColumn column) {
    setState(() => _sort = _sort == column ? null : column);
  }

  List<LotShareRow> _sorted(List<LotShareRow> rows) {
    final column = _sort;
    if (column == null) return rows;
    final indexed = rows.indexed.toList();
    indexed.sort((a, b) {
      final order = _compare(b.$2, a.$2, column);
      if (order != 0) return order;
      return a.$1.compareTo(b.$1);
    });
    return [for (final row in indexed) row.$2];
  }

  int _compare(LotShareRow a, LotShareRow b, _ShareColumn column) {
    if (column == _ShareColumn.label) {
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    }
    return _number(a, column).compareTo(_number(b, column));
  }

  int _number(LotShareRow row, _ShareColumn column) {
    return switch (column) {
      _ShareColumn.available => row.available,
      _ShareColumn.reserved => row.reserved,
      _ShareColumn.sold => row.sold,
      _ShareColumn.total || _ShareColumn.percent => row.total,
      _ShareColumn.label => 0,
    };
  }

  Widget _header(
    BuildContext context,
    String text,
    _ShareColumn column, {
    Color? color,
  }) {
    final selected = _sort == column;
    return InkWell(
      onTap: () => _toggle(column),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: _cellText(context, text, header: true, color: color),
            ),
            if (selected) ...[
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_downward,
                size: 11,
                color: color ?? AppColors.slate,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _countColor(int value, Color color) {
    return value == 0 ? AppColors.slate : color;
  }

  String _percent(int units, int garments) {
    if (garments <= 0) return '0%';
    return '${PercentFormat.of(units / garments * 100)}%';
  }

  List<Widget> _rowCells(BuildContext context, LotShareRow row, int garments) {
    final open = widget.onRowTap == null ? null : () => widget.onRowTap!(row);
    return [
      _cell(
        context,
        row.label,
        strong: true,
        color: open == null ? null : AppColors.terracotta,
        onTap: open,
      ),
      _cell(
        context,
        '${row.available}',
        color: _countColor(row.available, AppColors.terracotta),
        onTap: open,
      ),
      _cell(
        context,
        '${row.reserved}',
        color: _countColor(row.reserved, AppColors.warning),
        onTap: open,
      ),
      _cell(
        context,
        '${row.sold}',
        color: _countColor(row.sold, AppColors.stockOk),
        onTap: open,
      ),
      _cell(context, '${row.total}', strong: true, onTap: open),
      _cell(context, _percent(row.total, garments), strong: true, onTap: open),
    ];
  }

  Widget _cell(
    BuildContext context,
    String text, {
    bool strong = false,
    Color? color,
    VoidCallback? onTap,
  }) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: _cellText(context, text, strong: strong, color: color),
    );
    if (onTap == null) return child;
    return InkWell(onTap: onTap, child: child);
  }

  Widget _cellText(
    BuildContext context,
    String text, {
    bool header = false,
    bool strong = false,
    Color? color,
  }) {
    final theme = Theme.of(context).textTheme;
    final style = header
        ? theme.labelSmall?.copyWith(fontWeight: FontWeight.w700, color: color)
        : theme.bodyMedium?.copyWith(
            fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
            color: color,
          );
    return Text(
      text,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}
