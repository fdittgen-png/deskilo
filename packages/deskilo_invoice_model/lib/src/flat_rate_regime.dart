// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The flat-rate regime of a business that charges no VAT, where its country has more than one. A country has a regime when
// the tax reference holds its note, so a country or a server without that row offers nothing and prints what it always did.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'vat_regime.dart';

/// The key of the regime a business chose, in `workspaces.invoice_legal` and in the legal snapshot of an invoice.
const flatRateRegimeKey = 'flat_rate_regime';

/// The regime of associations (Italy: art. 86 D.Lgs. 117/2017). The ordinary regime has no value of its own: it is the
/// absence of this one.
const associationsFlatRate = 'associations';

/// Whether a business in [country] that stands towards VAT as [regime] is asked for its flat-rate regime on the day [asOf].
bool offersAssociationsFlatRate(
  String country,
  VatRegime? regime, {
  String? asOf,
  required TaxReferenceSet reference,
}) =>
    regime != null &&
    regime != VatRegime.vatRegistered &&
    flatRateNote(associationsFlatRate, country, asOf: asOf, reference: reference) != null;

/// The note of the flat-rate regime [flatRate] in the words of [country], as in force on [asOf]; null for the ordinary
/// regime and where the country has no such regime.
String? flatRateNote(String flatRate, String country, {String? asOf, required TaxReferenceSet reference}) =>
    flatRate.isEmpty ? null : reference.ownMentionFor('exempt_$flatRate', country, asOf: asOf);
