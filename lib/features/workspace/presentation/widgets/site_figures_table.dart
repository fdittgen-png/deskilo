// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites as a table where the columns have room, and as a card per site where they have not.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/site_figures.dart';
import '../site_figure_words.dart';

/// The least width of the column with the names, and of one with a figure, at the usual size of text.
// content-fit: "Nicht zugeordnet" and "Genutzte Stunden" fit, and an amount of seven digits with its currency
const double _nameWidth = 168, _figureWidth = 116;

/// One row: a site, what is not placed, or the sum.
typedef _Row = ({LocalKey key, String name, bool isSum, num Function(SiteFigurePart part) amountOf});

/// [read] side by side: the sites, what is not placed, and the figure of the whole business.
class SiteFiguresTable extends StatelessWidget {
  const SiteFiguresTable({required this.read, required this.figures, super.key});

  final SiteFigures read;

  /// The figures shown, in their order.
  final List<SiteFigure> figures;

  /// The rows, in their order.
  List<_Row> _rows(BuildContext context) {
    final l10n = context.l10n;
    return [
      for (final site in read.sites)
        (
          key: ValueKey('site-figures-${site.id}'),
          name: figuredSiteName(l10n, site),
          isSum: false,
          amountOf: (part) => part.sites[site.id] ?? 0,
        ),
      (
        key: const ValueKey('site-figures-not-placed'),
        name: l10n.siteFiguresNotPlaced,
        isSum: false,
        amountOf: (part) => part.notPlaced,
      ),
      (key: const ValueKey('site-figures-sum'), name: l10n.siteFiguresSum, isSum: true, amountOf: (part) => part.total),
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final needed = MediaQuery.textScalerOf(context).scale(_nameWidth + _figureWidth * figures.length);
      final rows = _rows(context);
      return needed <= box.maxWidth ? _table(context, rows) : _cards(context, rows);
    },
  );

  /// A row per site and a column per figure.
  Widget _table(BuildContext context, List<_Row> rows) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final line = BorderSide(color: theme.colorScheme.outlineVariant);
    return KitCard(
      child: Table(
        key: const ValueKey('site-figures-table'),
        columnWidths: const {0: FlexColumnWidth(_nameWidth / _figureWidth)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(border: Border(bottom: line)),
            children: [
              _cell(Text(l10n.stockPlaceKindSite, style: theme.textTheme.labelLarge)),
              for (final figure in figures)
                _cell(
                  Text(siteFigureName(l10n, figure), style: theme.textTheme.labelLarge, textAlign: TextAlign.end),
                  key: ValueKey('site-figures-column-${figure.name}'),
                ),
            ],
          ),
          for (final row in rows)
            TableRow(
              key: row.key,
              decoration: BoxDecoration(border: row.isSum ? Border(top: line) : null),
              children: [
                _cell(Text(row.name, style: _style(theme, row))),
                for (final figure in figures)
                  _cell(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final amount in siteFigureAmounts(context, read.figures[figure]!, row.amountOf))
                          Text(amount, style: _style(theme, row), textAlign: TextAlign.end),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// A card per row, the figures one under the other.
  Widget _cards(BuildContext context, List<_Row> rows) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('site-figures-cards'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: KitCard(
              key: row.key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(row.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  for (final figure in figures)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      // the amount goes under its name where a line has no room for both
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: AppSpacing.md,
                        children: [
                          Text(siteFigureName(l10n, figure)),
                          Text(
                            siteFigureAmounts(context, read.figures[figure]!, row.amountOf).join('\n'),
                            textAlign: TextAlign.end,
                            style: _style(theme, row),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// The sum stands out.
  TextStyle? _style(ThemeData theme, _Row row) =>
      row.isSum ? theme.textTheme.bodyMedium?.emphasised : theme.textTheme.bodyMedium;

  /// One cell with room around it.
  Widget _cell(Widget child, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
    child: child,
  );
}
