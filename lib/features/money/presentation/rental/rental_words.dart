// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- what a refused rental or price says: the rental's own codes, the place's booking refusals, then the
// app's known refusals; never the server's text.
import '../../../../core/codes/dk_code.dart';
import '../../../../core/codes/pg_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../l10n/app_localizations.dart';

/// The words of [refusal] for a rental or its prices.
String rentalRefusalText(AppLocalizations l10n, Refusal refusal) => switch (refusal.code) {
  DkCode.dkk38 => l10n.spaceRentalNoFee,
  DkCode.dkk39 => l10n.spaceRentalCustomerGone,
  DkCode.dkk40 => l10n.spaceRentalOff,
  DkCode.dkk41 => l10n.spaceRentalBadPlace,
  DkCode.dkk42 => l10n.spaceRentalBandsOverlap, // #4720
  DkCode.dkk37 => l10n.bookingPlaceHoldsClass,
  PgCode.exclusionViolation => l10n.spaceRentalTaken,
  _ => knownRefusalText(l10n, refusal) ?? l10n.bookChartRefused,
};
