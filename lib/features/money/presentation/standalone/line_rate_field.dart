// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT rate of a document's line. Every choice shows its figure and, for the one the line starts with, where it comes
// from; a business that charges no VAT has nothing to choose, only the reason to read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import 'standalone_line_form.dart';

/// How [rate] reads in a list to choose from: its figure and its name, or the name alone where it says the figure.
String vatRateText(AppFormat format, VatRate rate) =>
    rate.label.contains(format.number(rate.percent)) ? rate.label : '${format.ratePercent(rate.percent)} · ${rate.label}';

/// How the choice of no rate of its own reads: the usual one of [rates], with its figure where there is one.
String usualRateText(AppLocalizations l10n, AppFormat format, List<VatRate> rates) =>
    switch (rates.where((r) => r.isDefault).firstOrNull) {
      final usual? => l10n.standaloneRateUsual(format.ratePercent(usual.percent)),
      null => l10n.standaloneInvoiceLineRateDefault,
    };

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
    return vatRateText(appFormatOf(context), rate);
  }

  /// The words of the rate chosen, for a line that asks whether they fit beside the price; empty where none is asked.
  String shown(BuildContext context) {
    if (noVat != null || rates.isEmpty) return '';
    final chosen = rates.where((rate) => rate.id == form.rateId).firstOrNull;
    return chosen == null ? usualRateText(context.l10n, appFormatOf(context), rates) : _word(context, chosen);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (noVat case final reason?) {
      return Text(l10n.standaloneNoVatCharged(reason), key: ValueKey('standalone-line-$index-no-vat'));
    }
    if (rates.isEmpty) return const SizedBox.shrink();
    return AppDropdownField<String?>(
      key: ValueKey('standalone-line-$index-rate'),
      value: form.rateId,
      label: l10n.standaloneInvoiceLineRate,
      items: [
        (null, usualRateText(l10n, appFormatOf(context), rates)),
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
