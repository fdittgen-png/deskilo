// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT rate of a document's line. Every choice shows its figure and, for the one the line starts with, where it comes
// from; a business that charges no VAT has nothing to choose, only the reason to read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import 'standalone_line_form.dart';

/// The rate of line [index], or why there is none.
class LineRateField extends StatelessWidget {
  const LineRateField({
    super.key,
    required this.index,
    required this.form,
    required this.rates,
    required this.noVat,
    required this.enabled,
    required this.onChanged,
  });

  final int index;
  final StandaloneLineForm form;

  /// The rates to choose from; none shows no field.
  final List<VatRate> rates;

  /// Why the business charges no VAT; null when it charges it.
  final String? noVat;
  final bool enabled;
  final VoidCallback onChanged;

  /// How [rate] reads: its figure, then where it comes from while the pick brought it, else its own name.
  String _word(BuildContext context, VatRate rate) {
    final l10n = context.l10n;
    final figure = appFormatOf(context).ratePercent(rate.percent);
    if (rate.id == form.pickedRateId) {
      return form.serviceId == null ? l10n.standaloneRateFromItem(figure) : l10n.standaloneRateFromService(figure);
    }
    // a name that is the figure, or says it, needs it no second time
    return rate.label.contains(appFormatOf(context).number(rate.percent)) ? rate.label : '$figure · ${rate.label}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (noVat case final reason?) {
      return Text(l10n.standaloneNoVatCharged(reason), key: ValueKey('standalone-line-$index-no-vat'));
    }
    if (rates.isEmpty) return const SizedBox.shrink();
    final usual = rates.where((r) => r.isDefault).firstOrNull;
    return AppDropdownField<String?>(
      key: ValueKey('standalone-line-$index-rate'),
      value: form.rateId,
      label: l10n.standaloneInvoiceLineRate,
      items: [
        (
          null,
          usual == null
              ? l10n.standaloneInvoiceLineRateDefault
              : l10n.standaloneRateUsual(appFormatOf(context).ratePercent(usual.percent)),
        ),
        for (final r in rates) (r.id, _word(context, r)),
      ],
      onChanged: enabled
          ? (id) {
              form.rateId = id;
              onChanged();
            }
          : null,
    );
  }
}
