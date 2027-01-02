// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #896/#2355 — WHEN the VAT falls due, as the legal identity asks it: the
// country's legal rule first, then only the options that country's law
// allows (France's debits, a cash scheme elsewhere). It decides which
// period a declaration covers, and it is printed on every invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../invoice_actions.dart' show watchWorkspaceTaxReference;
import '../vat_tax_point_labels.dart';

/// The words the field shows for [value] in [country], for a form that asks whether they fit beside another field; empty
/// while the tax reference is not read.
String vatTaxPointChosen(BuildContext context, WidgetRef ref, {required String country, required VatTaxPointOption value}) {
  final reference = watchWorkspaceTaxReference(ref);
  if (reference == null) return '';
  final policy = vatTaxPointPolicy(country, reference: reference);
  final goodsApart = vatGoodsTaxPoint(country, asOf: isoDay(ref.watch(clockProvider).now()), reference: reference) != null;
  return vatTaxPointOptionLabel(context.l10n, policy, policy.effective(value), goodsApart: goodsApart);
}

/// When the VAT falls due, chosen among what the law of [country] allows.
class VatTaxPointField extends ConsumerWidget {
  const VatTaxPointField({
    super.key,
    required this.country,
    required this.value,
    required this.onChanged,
  });

  /// The seller's country (ISO 3166-1 alpha-2).
  final String country;
  final VatTaxPointOption value;
  final ValueChanged<VatTaxPointOption> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final reference = watchWorkspaceTaxReference(ref);
    if (reference == null) return const SizedBox.shrink();
    final policy = vatTaxPointPolicy(country, reference: reference);
    // where goods fall due apart, the choice is about services and says so
    final goodsApart = vatGoodsTaxPoint(country, asOf: isoDay(ref.watch(clockProvider).now()), reference: reference) != null;
    return AppDropdownField<VatTaxPointOption>(
      key: const ValueKey('legal-identity-exigibility'),
      label: vatWords(l10n).vatExigibilityTitle,
      helper: goodsApart ? vatWords(l10n).vatExigibilitySubtitleGoodsApart : vatWords(l10n).vatExigibilitySubtitle,
      value: policy.effective(value),
      items: [for (final option in policy.options) (option, vatTaxPointOptionLabel(l10n, policy, option, goodsApart: goodsApart))],
      onChanged: (v) => onChanged(v ?? value),
    );
  }
}
