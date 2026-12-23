// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a room's hire: what it costs and how that came about, until when cancelling is free, what is charged, and
// what cancelling costs now. Every amount is the server's; a share is named in percent until the server says its amount.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/space_rental.dart' show PriceLineMode;
import '../../money/presentation/rental/rental_words.dart' show priceUnitLabel;
import '../../money/presentation/standalone/standalone_missing_text.dart' show standaloneMissingSentence;
import '../domain/session_room_hire.dart';
import '../domain/session_room_reservations.dart';

/// What [terms] cost and how that came about: the amount, and the units at their price unless the unit is unknown here.
List<String> roomHirePriceLines(AppLocalizations l10n, AppFormat format, RoomHireTerms terms) => [
  l10n.sessionRoomHirePrice(format.money(terms.amountMinor, currency: terms.currency)),
  if (terms.mode == PriceLineMode.flat)
    l10n.sessionRoomHireHowWhole
  else if (terms.unit case final unit?)
    l10n.sessionRoomHireHow(
      format.number(terms.units),
      format.money(terms.unitPriceMinor, currency: terms.currency),
      priceUnitLabel(l10n, unit),
    ),
];

/// Until when [terms] let their practitioner cancel for nothing a reservation that starts at [startsAt], and the share
/// after that, as it stands at [now].
String roomHireCancelLine(
  AppLocalizations l10n,
  AppFormat format,
  RoomHireTerms terms, {
  required DateTime startsAt,
  required DateTime now,
}) {
  if (terms.lateSharePercent == 0 || !terms.cancelUntil.isBefore(startsAt)) return l10n.sessionRoomHireFreeUntilStart;
  final share = format.ratePercent(terms.lateSharePercent);
  return now.isAfter(terms.cancelUntil)
      ? l10n.sessionRoomHireLateNow(share)
      : l10n.sessionRoomHireFreeUntil(format.datesAndTime(DateShape.weekdayMonthDay, terms.cancelUntil), share);
}

/// What is charged, and the invoice it is on.
List<String> roomHireChargeLines(AppLocalizations l10n, AppFormat format, RoomHireCharge charge) {
  final amount = format.money(charge.amountMinor, currency: charge.currency);
  return [
    if (charge.late) l10n.sessionRoomHireChargedLate(amount) else l10n.sessionRoomHireCharged(amount),
    switch (charge) {
      RoomHireCharge(:final invoiceNumber?) => l10n.sessionRoomHireInvoice(invoiceNumber),
      RoomHireCharge(held: true) => l10n.sessionRoomHireInvoiceHeld,
      _ => l10n.sessionRoomHireNotInvoiced,
    },
  ];
}

/// What holds the invoice of a hire back and how it is put right, from the [facts] the server names (comma-separated).
String roomHireHeldWords(AppLocalizations l10n, String facts) => switch (RoomHireLack.of(facts)) {
  RoomHireLack.customer => l10n.sessionRoomHireHeldCustomer,
  RoomHireLack.currency => l10n.sessionRoomHireHeldCurrency,
  RoomHireLack.service => l10n.sessionRoomHireHeldService(l10n.settingLabelSessionsRoomHireService),
  RoomHireLack.unknown => standaloneMissingSentence(l10n, facts.split(',')),
};

/// What cancelling costs the practitioner who reads [record] of their own reservation [details]; null for one that never
/// had a price.
String? roomCancelCostWords(AppLocalizations l10n, AppFormat format, RoomHireRecord record, RoomHoldDetails details) {
  final terms = record.terms;
  if (terms == null) return null;
  final due = record.cancelNowMinor ?? 0;
  if (due > 0) return l10n.sessionRoomCancelCosts(format.money(due, currency: terms.currency));
  return details.setByBusiness ? l10n.sessionRoomCancelFreeBusiness : l10n.sessionRoomCancelFree;
}

/// That the business reserved or moved [details] for its practitioner, and who did; nothing the practitioner did
/// themselves is said.
List<String> roomSetByWords(AppLocalizations l10n, RoomHoldDetails details) => [
  if (details.practitionerId != null) ...[
    if (details.madeBy case RoomActor(business: true, :final name))
      if (name.isEmpty) l10n.sessionRoomMadeByBusiness else l10n.sessionRoomMadeByFor(name),
    if (details.movedBy case RoomActor(business: true, :final name))
      if (name.isEmpty) l10n.sessionRoomMovedByBusiness else l10n.sessionRoomMovedByFor(name),
  ],
];
