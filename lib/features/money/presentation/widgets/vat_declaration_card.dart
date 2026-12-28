// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — one saved VAT declaration: its period and stage, its lines, its
// totals and balance, the filing reference, and the actions the screen
// passes in. Moved whole from vat_declarations_screen.dart.
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../application/vat_declaration_rows.dart';
import '../vat_tax_point_labels.dart';

class VatDeclarationCard extends StatelessWidget {
  const VatDeclarationCard({
    super.key,
    required this.row,
    required this.statusLabel,
    required this.lineNote,
    required this.actions,
  });

  final VatDeclarationRow row;
  final String statusLabel;

  /// What a line is beside its rate (deductible VAT, a correction).
  final String Function(VatDeclarationLine line) lineNote;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    final declaration = row.declaration;
    // #5002 -- amounts as every money page writes them, in the declaration's currency
    final money = appFormatOf(context).moneyIn(declaration.currency);
    return Card(
  key: ValueKey(
      'vat-decl-${declaration.id}'),
  child: Padding(
    padding: AppSpacing.lgAll,
    child: Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${dateFormat.format(declaration.periodStart)}'
                ' – '
                '${dateFormat.format(declaration.periodEnd)}',
                style: theme
                    .textTheme.titleMedium,
              ),
            ),
            ReadOnlyChip(
              key: ValueKey(
                  'vat-decl-status-${declaration.id}'),
              label: statusLabel,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final line in declaration.boxLines)
          Text(
            key: line.isCorrection
                ? ValueKey(
                    'vat-decl-correction-${declaration.id}-${line.corrects}')
                : null,
            factLine(l10n, [
              if (VatDeclarationRow.hasNote(line)) lineNote(line),
              '${VatDeclarationRow.percentLabel(line.percent, appFormatOf(context).locale)}'
                  '${line.category.isEmpty ? '' : ' ${vatLineCategory(l10n, line.category)}'}',
              l10n.vatDeclNetAmount(
                  money.formatMinor(line.netCents)),
              l10n.vatDeclVatAmount(
                  money.formatMinor(line.vatCents)),
            ]),
            style:
                theme.textTheme.bodySmall,
          ),
        if (row.hasCorrections)
          Text(
            vatWords(l10n).vatDeclCorrectionsNote,
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.vatDeclTotalsLine(
            money.formatMinor(declaration.totalNetCents),
            money.formatMinor(declaration.totalVatCents),
            declaration.invoiceCount,
          ),
          style: theme.textTheme.bodyMedium
              ?.copyWith(
                  fontWeight:
                      FontWeight.w600),
        ),
        if (declaration.abroadNetCents != 0)
          Text(
            key: ValueKey('vat-decl-abroad-${declaration.id}'),
            vatAbroadNote(l10n, appFormatOf(context), declaration),
            style: theme.textTheme.bodySmall,
          ),
        // #2357 — with deductible VAT, what is
        // left to pay, or to claim back.
        if (row.hasInputVat)
          Text(
            key: ValueKey(
                'vat-decl-balance-${declaration.id}'),
            '${row.payable ? vatWords(l10n).vatDeclPayable : vatWords(l10n).vatDeclCredit}: '
            '${money.formatMinor(row.balanceCents)}',
            style: theme.textTheme.bodyMedium,
          ),
        if (row.filedLine case final filed?)
          Text(
            filed,
            style: theme.textTheme.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        const SizedBox(height: AppSpacing.sm),
        actions,
      ],
    ),
  ),
);
  }
}
