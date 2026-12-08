// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- what a refused rental or price says (the rental's own codes, the place's booking refusals, then the
// app's known refusals; never the server's text), and how a rate card's units and lines read.
import '../../../../core/codes/dk_code.dart';
import '../../../../core/codes/pg_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/space_rental.dart';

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

/// The name of one [unit].
String priceUnitLabel(AppLocalizations l10n, PriceUnit unit) => switch (unit) {
  PriceUnit.hour => l10n.spaceRentalUnitHour,
  PriceUnit.halfDay => l10n.spaceRentalUnitHalfDay,
  PriceUnit.day => l10n.spaceRentalUnitDay,
  PriceUnit.week => l10n.spaceRentalUnitWeek,
  PriceUnit.month => l10n.spaceRentalUnitMonth,
  PriceUnit.year => l10n.spaceRentalUnitYear,
  PriceUnit.flat => l10n.spaceRentalUnitFlat,
  PriceUnit.session => l10n.spaceRentalUnitSession,
};

/// One line as it reads: "day 1–4: €120.00 each", "week from 1: €450.00 each".
String priceLineText(AppLocalizations l10n, MoneyFormat money, PriceRuleLine line) {
  final band = line.toUnits == null
      ? l10n.spaceRentalBandFrom('${line.fromUnits}')
      : l10n.spaceRentalBandRange('${line.fromUnits}', '${line.toUnits}');
  final price = money.formatMinor(line.priceMinor);
  final unit = priceUnitLabel(l10n, line.unit);
  return switch (line.mode) {
    PriceLineMode.perUnit => l10n.spaceRentalLineEach(unit, band, price),
    PriceLineMode.flat => l10n.spaceRentalLineWhole(unit, band, price),
  };
}
