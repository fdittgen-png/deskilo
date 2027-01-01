// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The quantity to credit of each line of an invoice, and which lines are
// credited together.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_line_text.dart';
import '../report_strings_l10n.dart';
import '../widgets/purchase_labels.dart';

final _quantityChars = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

/// [quantity] of [line] with its unit.
String creditQuantityWithUnit(AppLocalizations l10n, AppFormat format, CreditableLine line, String quantity) {
  final unit = (line.line.commercial! as CommercialLineV1).unit;
  return quantityTextInUnit(l10n, format, quantity, unit.label.isEmpty ? unit.code : unit.label);
}

/// What is left of [line], with its unit.
String _leftText(AppLocalizations l10n, AppFormat format, CreditableLine line) => creditQuantityWithUnit(l10n, format, line, line.left.text);

/// What is wrong with the quantity [text] typed for [line]; null when it can be sent.
String? creditQuantityError(AppLocalizations l10n, AppFormat format, CreditableLine line, String text) =>
    switch (creditQuantityProblem(line, text)) {
      CreditQuantityProblem.malformed || CreditQuantityProblem.notPositive => l10n.invoiceCreditNoteQuantityInvalid,
      CreditQuantityProblem.overLeft => l10n.invoiceCreditNoteAtMost(_leftText(l10n, format, line)),
      null => null,
    };

/// Makes each of the [fields] of [lines] that are credited together follow the
/// one that is typed in: the server takes them in one quantity or refuses them.
void keepCreditedTogether(FormControllers fields, List<CreditableLine> lines) {
  for (final line in lines) {
    final others = creditedTogether(line, lines).difference({line.lineId});
    if (others.isEmpty) continue;
    final field = fields[line.lineId];
    field.addListener(() {
      for (final id in others) {
        if (fields[id].text != field.text) fields[id].text = field.text;
      }
    });
  }
}

/// The quantity field of each of the [lines] of [invoice], in the invoice's order.
class CreditNoteLineFields extends StatelessWidget {
  /// Shows [fields], one for each line under its id.
  const CreditNoteLineFields({super.key, required this.invoice, required this.lines, required this.fields});

  /// The invoice that is credited.
  final Invoice invoice;

  /// What can still be credited of it.
  final List<CreditableLine> lines;

  /// The controllers of the form.
  final FormControllers fields;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = reportStringsFor(context);
    // a line that is credited with others says so
    final grouped = {
      for (final l in lines)
        if (creditedTogether(l, lines).length > 1) l.lineId,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final l in lines) ...[
          AppTextField(
            key: ValueKey('invoice-credit-qty-${l.lineId}'),
            controller: fields[l.lineId],
            fieldKey: l.lineId,
            label: l10n.invoiceCreditNoteLineLabel(
              invoiceLineText(words, l.line, period: invoice.period),
              _leftText(l10n, appFormatOf(context), l),
            ),
            helper: grouped.contains(l.lineId) ? l10n.invoiceCreditNoteTogether : null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: _quantityChars,
          ),
          const FormGap(),
        ],
      ],
    );
  }
}
