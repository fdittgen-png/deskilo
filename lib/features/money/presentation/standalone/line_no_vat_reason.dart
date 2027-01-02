// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a line of a checked draft has no VAT, in words, from what the server froze on it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../l10n/app_localizations.dart';

/// The one sentence beside the zero of [line], read from its frozen category and place; null for a line with VAT, and for
/// one the business itself charges none on ([chargesVat]), which is no matter of the line.
String? lineNoVatReason(AppLocalizations l, InvoiceLine line, {bool chargesVat = true}) {
  final facts = line.commercial;
  final place = facts is CommercialLineV1 ? facts.placeCountry : '';
  // work on a building at home takes no other category unless the customer's treatment says so
  final byTreatment = facts is CommercialLineV1 && facts.supply == CommercialSupply.property && place.isEmpty;
  final reason = switch (line.vatCategory) {
    uncl5305ReverseCharge || 'G' when place.isNotEmpty => l.noVatBuildingAbroad(localizedCountryName(l, place)),
    uncl5305ReverseCharge || 'G' when byTreatment => l.noVatSetOnCustomer,
    uncl5305ReverseCharge => l.noVatCustomerOwes,
    uncl5305UnionGoods => l.documentNoVatUnionGoods,
    'G' when line.goodsFreeOfVat != null => l.documentNoVatGoodsLeave,
    'G' => l.documentNoVatExport,
    'E' when chargesVat => l.documentNoVatExempt,
    _ => null,
  };
  return reason == null ? null : l.documentNoVatLine(reason);
}
