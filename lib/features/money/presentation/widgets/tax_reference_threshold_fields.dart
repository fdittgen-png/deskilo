// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5227 -- a threshold's two amounts (the threshold and, for the Italian stamp duty, the charge once it is passed) are
// amounts of the row's own currency, typed as a person writes money ("85 000", "2,00") and never in minor units. Too many
// decimals for the currency are refused under the field; the store still receives integer minor units, as before. Until
// the row names a currency the business's own currency reads the amounts; with neither the amounts wait for a currency.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';

/// The form's field that names the row's currency.
const _currencyField = 'currency';

/// The currency a threshold's amounts are read in: the row's, else the business's; null while neither is a currency.
String? _currency(FormControllers fields, AppFormat format) {
  for (final code in [fields.text(_currencyField).toUpperCase(), format.currencyCode]) {
    if (Currencies.isKnown(code)) return code.trim().toUpperCase();
  }
  return null;
}

/// The starting text of the two amount fields, from the version copied, in the person's format.
Map<String, String> thresholdTexts(TaxValue? v, AppFormat format) => switch (v) {
  ThresholdValue(:final cents, :final chargeCents, :final currency) when Currencies.isKnown(currency) => {
    'cents': amountInputText(cents, currency: currency, locale: format.locale),
    'charge_cents': chargeCents == 0 ? '' : amountInputText(chargeCents, currency: currency, locale: format.locale),
  },
  ThresholdValue(:final cents, :final chargeCents) => {'cents': '$cents', 'charge_cents': chargeCents == 0 ? '' : '$chargeCents'},
  _ => const {'cents': '', 'charge_cents': ''},
};

AmountRead _read(FormControllers fields, String k, AppFormat format) => switch (_currency(fields, format)) {
  final c? => format.readAmount(fields.text(k), currency: c, allowNegative: false),
  null => (minor: null, problem: null),
};

/// The `threshold` value the form stands for, with its [effect]: both amounts in minor units of the row's currency, the
/// charge 0 when blank.
ThresholdValue thresholdValueOf(FormControllers fields, String effect, AppFormat format) => ThresholdValue(
  cents: _read(fields, 'cents', format).minor ?? 0,
  effect: effect,
  currency: fields.text(_currencyField).toUpperCase(),
  chargeCents: _read(fields, 'charge_cents', format).minor ?? 0,
);

/// The refusals of the `threshold` form: a currency, a threshold above zero, and amounts the currency can hold.
FieldErrors thresholdFieldErrors(AppLocalizations l10n, FormControllers fields, AppFormat format) {
  final currency = _currency(fields, format);
  final cents = _read(fields, 'cents', format);
  final charge = _read(fields, 'charge_cents', format);
  return {
    if (cents.problem case final p? when currency != null)
      'cents': amountInputProblemText(l10n, p, currency: currency)
    else if ((cents.minor ?? 0) <= 0)
      'cents': l10n.taxRefInvalidNumber,
    if (charge.problem case final p? when currency != null) 'charge_cents': amountInputProblemText(l10n, p, currency: currency),
    if (fields.text(_currencyField).length != 3) _currencyField: l10n.taxRefRequired,
  };
}

/// The amount field [k] of a threshold, in the currency the row names (redrawn when the currency changes); [isRequired]
/// for the threshold itself. Without any currency there is nothing to read an amount in: the field waits, unshown, for
/// the currency above it.
Widget thresholdAmountField(FormControllers fields, String k, String label, AppFormat format, {required bool isRequired}) =>
    Padding(
  padding: const EdgeInsets.only(bottom: AppSpacing.md),
  child: ValueListenableBuilder(
    valueListenable: fields[_currencyField],
    builder: (context, _, _) => switch (_currency(fields, format)) {
      final c? => AppAmountField(key: ValueKey('tax-ref-$k'), controller: fields[k], fieldKey: k, label: label, currency: c,
        allowNegative: false, isRequired: isRequired),
      null => const SizedBox.shrink(),
    },
  ),
);
