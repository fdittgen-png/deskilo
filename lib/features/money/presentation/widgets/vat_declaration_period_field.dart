// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2357 — how often the workspace files its VAT return, asked on the
// legal identity beside the tax point, and the words the declarations
// screen uses for a period of that length.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../vat_tax_point_labels.dart';

/// The period's length, as an owner reads it.
String vatDeclarationPeriodName(
  AppLocalizations l10n,
  VatDeclarationPeriod period,
) {
  final words = vatWords(l10n);
  return switch (period) {
    VatDeclarationPeriod.month => words.vatDeclPeriodMonth,
    VatDeclarationPeriod.quarter => words.vatDeclPeriodQuarter,
    VatDeclarationPeriod.annual => words.vatDeclPeriodAnnual,
  };
}

/// One filing period: « September 2026 », « Q3 2026 », « 2026 ».
String vatFilingPeriodLabel(
  AppLocalizations l10n,
  VatFilingPeriod period,
  AppFormat format,
) {
  final start = period.start;
  final months =
      (period.end.year - start.year) * 12 + period.end.month - start.month + 1;
  if (months >= 12) return '${start.year}';
  if (months == 3) return 'Q${(start.month - 1) ~/ 3 + 1} ${start.year}';
  return format.dates(DateShape.monthYear).format(start);
}

/// The field; the screen shows it while VAT declarations are on.
class VatDeclarationPeriodField extends StatelessWidget {
  const VatDeclarationPeriodField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final VatDeclarationPeriod value;
  final ValueChanged<VatDeclarationPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = vatWords(l10n);
    final field = DropdownButtonFormField<VatDeclarationPeriod>(
      key: const ValueKey('legal-identity-declaration-period'),
      initialValue: value,
      isExpanded: true,
      items: [
        for (final period in VatDeclarationPeriod.values)
          DropdownMenuItem(
            value: period,
            child: Text(vatDeclarationPeriodName(l10n, period)),
          ),
      ],
      onChanged: (v) => onChanged(v ?? value),
      decoration: InputDecoration(
        labelText: words.vatDeclPeriodField,
        helperMaxLines: 4,
        helperText: words.vatDeclPeriodHint,
        suffixIcon: HelpDot(
          words.helpTopicVat,
          anchor: MoneyHelpAnchor.moneyVatDeclaration,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: field,
    );
  }
}
