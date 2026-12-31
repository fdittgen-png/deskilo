// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The return of a business that collects sales tax and charges no VAT: the period, what the return leaves out of the till,
// and the worksheet. Nothing about VAT, which it does not declare.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../sales_tax_worksheet_actions.dart';
import 'vat_declaration_period_field.dart';

/// Asks for one of [periods] and offers the worksheet of it.
class SalesTaxReturnBody extends StatefulWidget {
  const SalesTaxReturnBody({required this.workspaceId, required this.periods, super.key});

  final String workspaceId;

  /// The periods to choose from, the newest first.
  final List<VatFilingPeriod> periods;

  @override
  State<SalesTaxReturnBody> createState() => _SalesTaxReturnBodyState();
}

class _SalesTaxReturnBodyState extends State<SalesTaxReturnBody> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    // the list may have become shorter since the choice was made
    final index = _index.clamp(0, widget.periods.length - 1);
    final period = widget.periods[index];
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        AppDropdownField<int>(
          key: const ValueKey('sales-tax-period'),
          label: l10n.vatDeclPeriod,
          value: index,
          help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatDeclaration),
          items: [for (final (i, p) in widget.periods.indexed) (i, vatFilingPeriodLabel(l10n, p, format))],
          onChanged: (value) => setState(() => _index = value ?? 0),
        ),
        ReturnTillLeftOut(period: (workspaceId: widget.workspaceId, from: period.start, to: period.end, issuerSiteId: null)),
        SalesTaxWorksheetButton(start: period.start, end: period.end),
      ],
    );
  }
}
