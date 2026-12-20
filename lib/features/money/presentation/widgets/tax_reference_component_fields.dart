// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2539 -- the `rate_component` rows of the tax reference editor: the taxes
// inside a combined rate typed one per line as `scheme, authority, percent`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/rate_component_conflict.dart';

/// #3487 — a rate typed in a tax reference field: one separator, `.` or
/// `,`, always the decimal one.
double? parseRateInput(String text) =>
    parseDecimalInput(text, grouping: false)?.toDouble();

/// The taxes typed in [text], or null when a line is not of the form
/// `scheme, authority, percent` (percent above 0 up to 99.999) or there is none.
List<RateComponent>? parseRateComponents(String text) {
  final out = <RateComponent>[];
  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) continue;
    final parts = line.split(',').map((p) => p.trim()).toList();
    if (parts.length != 3 || parts[0].isEmpty || parts[1].isEmpty) return null;
    final pct = parseRateInput(parts[2]);
    if (pct == null || pct <= 0 || pct > 99.999) return null;
    out.add(RateComponent(scheme: parts[0], authority: parts[1], percent: pct));
  }
  return out.isEmpty ? null : out;
}

/// Whether [components] exist and add up to the combined [percent].
bool rateComponentsAddUp(List<RateComponent>? components, double? percent) {
  if (components == null || percent == null) return false;
  final sum = components.fold<double>(0, (s, c) => s + c.percent);
  return (sum - percent).abs() < 1e-9;
}

/// [value]'s taxes as the editor shows them.
String rateComponentsText(RateComponentValue value) => [
  for (final c in value.components)
    '${c.scheme}, ${c.authority}, ${percentText(c.percent)}',
].join('\n');

/// The multi-line field of the taxes.
Widget rateComponentsField(FormControllers fields, AppLocalizations l10n) =>
    AppTextField(
      key: const ValueKey('tax-ref-components'),
      controller: fields['components'],
      fieldKey: 'components',
      label: l10n.taxRefRateComponents,
      maxLines: 4,
    );

/// #5117 -- the key of a stored value that would split the same combined [percent] differently on a common day, for
/// the form's `country`, `key`, `components` and `valid_from` ([TaxReferenceQueries.rateComponentConflict], the twin
/// of the server's check); null when nothing competes or nothing is loaded (the server checks again).
String? rateComponentConflictIn(TaxReferenceSet? set, FormControllers fields, double percent) {
  final parts = parseRateComponents(fields.text('components'));
  if (set == null || parts == null) return null;
  return set.rateComponentConflict(
    country: fields.text('country'),
    key: fields.text('key'),
    percent: percent,
    components: parts,
    validFrom: fields.text('valid_from').trim(),
  );
}

/// #5117 -- the words of the server's refusal of a second split of one rate ([RateComponentConflict]): the same the
/// form shows before sending. Null for any other failure.
String? rateComponentRefusalText(AppLocalizations l10n, Object error) =>
    error is RateComponentConflict ? l10n.taxRefRateComponentConflict(error.key) : null;
