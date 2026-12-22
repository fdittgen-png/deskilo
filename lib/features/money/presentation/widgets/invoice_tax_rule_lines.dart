// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/invoice_tax_rules.dart';
import '../report_strings_l10n.dart';

/// The tax rules [invoice] froze at issue, folded under the amounts they
/// explain; nothing for a document that froze none.
List<Widget> invoiceTaxRuleLines(BuildContext context, Invoice invoice) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final lines = taxRuleLinesOf(
    reportStringsOf(l10n, formatLocale: format.locale),
    invoice,
    day: format.dates(DateShape.date).format,
  );
  if (lines.isEmpty) return const [];
  final theme = Theme.of(context);
  return [
    Material(
      // Its tile paints on the card it stands in, not under it.
      type: MaterialType.transparency,
      child: ExpansionTile(
        key: const ValueKey('invoice-tax-rules'),
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(l10n.invoiceTaxRulesTitle),
        children: [
          for (final (i, line) in lines.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                line,
                key: ValueKey('invoice-tax-rule-$i'),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    ),
  ];
}
