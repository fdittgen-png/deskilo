// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- what a refused rental or price says (the rental's own codes, the place's booking refusals, then the
// app's known refusals; never the server's text), and how a rate card's units and lines read.
import '../../../../core/codes/dk_code.dart';
import '../../../../core/codes/pg_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/rented_floor_refusal_from_json.dart';
import '../../domain/space_rental.dart';

/// The words of [refusal] for a rental of [place] (its name) or its prices; a day it names is written by [format].
String rentalRefusalText(
  AppLocalizations l10n,
  Refusal refusal, {
  required String place,
  required AppFormat format,
}) => switch (refusal.code) {
  DkCode.dkk48 => _rentedFloorText(l10n, rentedFloorRefusalOf(refusal), place, format),
  DkCode.dkk38 => l10n.spaceRentalNoFee,
  DkCode.dkk39 => l10n.spaceRentalCustomerGone,
  DkCode.dkk40 => l10n.spaceRentalOff,
  DkCode.dkk41 => l10n.spaceRentalBadPlace,
  DkCode.dkk42 => l10n.spaceRentalBandsOverlap, // #4720
  DkCode.dkk37 => l10n.bookingPlaceHoldsClass,
  PgCode.exclusionViolation => l10n.spaceRentalTaken,
  _ => knownRefusalText(l10n, refusal) ?? l10n.bookChartRefused,
};

/// What a rented floor's [refusal] of [place] says; a rule this version does not know, or one without its day, is said in
/// general: the business's own lease does not allow the rental.
String _rentedFloorText(AppLocalizations l10n, RentedFloorRefusal? refusal, String place, AppFormat format) =>
    switch (refusal) {
      (rule: RentedFloorRule.wholeLevel, day: _) => l10n.spaceRentalFloorWhole,
      (rule: RentedFloorRule.notLeased, day: _) => l10n.spaceRentalFloorNotLeased(place),
      (rule: RentedFloorRule.notYetAvailable, :final day?) => l10n.spaceRentalLeaseStarts(place, format.isoDay(day)),
      (rule: RentedFloorRule.noLongerAvailable, :final day?) => l10n.spaceRentalLeaseEnds(place, format.isoDay(day)),
      (rule: RentedFloorRule.notOpenToCustomer, day: _) => l10n.spaceRentalRoomMembersOnly(place),
      _ => l10n.spaceRentalLeaseRefuses(place),
    };

/// The name of one [unit].
String priceUnitLabel(AppLocalizations l10n, PriceUnit unit) => switch (unit) {
  PriceUnit.hour => l10n.roomOfferUnitHour,
  PriceUnit.halfDay => l10n.spaceRentalUnitHalfDay,
  PriceUnit.day => l10n.roomOfferUnitDay,
  PriceUnit.week => l10n.spaceRentalUnitWeek,
  PriceUnit.month => l10n.spaceRentalUnitMonth,
  PriceUnit.year => l10n.spaceRentalUnitYear,
  PriceUnit.flat => l10n.spaceRentalUnitFlat,
  PriceUnit.session => l10n.spaceRentalUnitSession,
};

/// What a [quote] counts: "2 × hour · €24.00", or "3 × day" for a price in all.
String rentalQuoteLine(AppLocalizations l10n, MoneyFormat money, RentalQuote quote) {
  final counted = '${quote.units} × ${priceUnitLabel(l10n, quote.unit)}';
  return switch (quote.mode) {
    PriceLineMode.perUnit => '$counted · ${money.formatMinor(quote.unitPriceMinor)}',
    PriceLineMode.flat => counted,
  };
}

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
