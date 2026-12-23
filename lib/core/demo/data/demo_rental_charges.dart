// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charges of the Demo's rentals. Which invoice a charge is on is read from the Demo's own invoices, so that issuing,
// voiding and crediting one changes the answer at once, as on the server.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'demo_rentals_domain.dart';
import 'reservations/demo_reservations_domain.dart';

/// One rental's charge as it was booked.
typedef DemoRentalCharge = ({
  String chargeId,
  String workspaceId,
  String reservationId,
  String memberId,
  RentalPlace place,
  DateTime startsAt,
  DateTime endsAt,
  RentalQuote quote,
  double vatPercent,
});

/// What the charges ask of the space they are in: its invoices, its bookings, the names of its customers and places, and
/// its clock and currency.
typedef DemoRentalBooks = ({
  Iterable<Invoice> Function() invoices,
  Reservation? Function(String reservationId) booking,
  String Function(String memberId) customer,
  String Function(RentalPlace place) place,
  DateTime Function(DateTime at) local,
  String currency,
});

/// The charges of one space's rentals, under the server's rules.
class DemoRentalCharges implements RentalChargeRepository {
  DemoRentalCharges(this.books);

  final DemoRentalBooks books;
  final charges = <DemoRentalCharge>[];

  /// Whether the booking of [charge] still counts: not cancelled, released or deleted.
  bool counts(DemoRentalCharge charge) => switch (books.booking(charge.reservationId)?.status) {
    ReservationStatus.reserved || ReservationStatus.checkedIn || ReservationStatus.completed => true,
    _ => false,
  };

  /// The invoice that bills [chargeId] and its line; null while none does. A voided invoice bills nothing.
  ({Invoice invoice, CommercialLineV1 line})? billedOn(String chargeId) {
    for (final invoice in books.invoices()) {
      if (invoice.isVoided || invoice.creditOfInvoiceId != null) continue;
      for (final l in invoice.lines) {
        if (l.commercial case final CommercialLineV1 c when c.reservationChargeId == chargeId) {
          return (invoice: invoice, line: c);
        }
      }
    }
    return null;
  }

  /// Whether the credit notes that stand took the whole of [line] of the invoice [invoiceId] back.
  bool _credited(String invoiceId, CommercialLineV1 line) {
    var left = line.amounts.grossMinor;
    for (final note in books.invoices()) {
      if (note.isVoided || note.creditOfInvoiceId != invoiceId) continue;
      for (final l in note.lines) {
        // a credit's amounts are negative
        if (l.commercial case final CommercialLineV1 c when c.creditsLineId == line.lineId) {
          left += c.amounts.grossMinor;
        }
      }
    }
    return left <= 0;
  }

  /// When the rental of [c] starts: its booking's time today, or the time it was booked for once that is gone.
  DateTime _startOf(DemoRentalCharge c) => books.booking(c.reservationId)?.startsAt ?? c.startsAt;

  /// When the rental of [c] ends, read as its start is.
  DateTime _endOf(DemoRentalCharge c) => books.booking(c.reservationId)?.endsAt ?? c.endsAt;

  /// The charge [chargeId] of [memberId], or null when that customer has none by this id.
  DemoRentalCharge? chargeOf(String memberId, String chargeId) =>
      charges.where((c) => c.chargeId == chargeId && c.memberId == memberId).firstOrNull;

  /// When the rental of [c] is, on the business's own clock.
  ({DateTime from, DateTime until}) localHours(DemoRentalCharge c) =>
      (from: books.local(_startOf(c)), until: books.local(_endOf(c)));

  /// The ledger's charges of [memberId]'s rentals, each with the number of the invoice of its own it is on, if any. The Demo
  /// keeps them here and not in its ledger. A cancelled rental on no invoice was given back in full and is left out.
  List<LedgerEntry> ledgerOf(String memberId) => [
    for (final c in charges)
      if (c.memberId == memberId)
        if ((billedOn(c.chargeId)?.invoice.number, localHours(c).from) case (final number, final day)
            when number != null || counts(c))
          LedgerEntry(
            id: c.chargeId,
            memberId: memberId,
            kind: LedgerKind.charge,
            category: LedgerCategory.service,
            amountCents: c.quote.amountMinor,
            description: books.place(c.place),
            period: '${day.year}-${'${day.month}'.padLeft(2, '0')}',
            createdAt: c.startsAt,
            occurredOn: DateTime(day.year, day.month, day.day),
            ownInvoiceNumber: number,
          ),
  ];

  /// Whether an invoice of the month already asks the person of [charge] for it: what they used in that month was billed
  /// after the rental was booked, so it is not offered a second time.
  bool _onMonthInvoice(DemoRentalCharge charge) {
    final day = books.local(charge.startsAt);
    final period = '${day.year}-${'${day.month}'.padLeft(2, '0')}';
    final booked = books.booking(charge.reservationId)?.system.createdAt;
    return books.invoices().any(
      (i) =>
          !i.isVoided &&
          i.creditOfInvoiceId == null &&
          i.memberId == charge.memberId &&
          i.period == period &&
          (i.kind == InvoiceKind.full || i.kind == InvoiceKind.usage) &&
          (booked == null || !i.issuedAt.isBefore(booked)),
    );
  }

  /// The charges of [workspaceId], the earliest first.
  List<DemoRentalCharge> _of(String workspaceId) => [
    for (final c in charges)
      if (c.workspaceId == workspaceId) c,
  ]..sort((a, b) => _startOf(a).compareTo(_startOf(b)));

  @override
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async => [
    for (final c in _of(workspaceId))
      if ((memberId == null || c.memberId == memberId) &&
          counts(c) &&
          billedOn(c.chargeId) == null &&
          !_onMonthInvoice(c))
        RentalToInvoice(
          chargeId: c.chargeId,
          reservationId: c.reservationId,
          memberId: c.memberId,
          customer: books.customer(c.memberId),
          place: books.place(c.place),
          startsAt: _startOf(c),
          endsAt: _endOf(c),
          unit: c.quote.unit,
          units: c.quote.units,
          unitFeeCents: c.quote.unitPriceMinor,
          amountCents: c.quote.amountMinor,
          vatPercent: c.vatPercent,
          currency: books.currency,
        ),
  ];

  @override
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {List<String>? reservationIds}) async => [
    for (final c in _of(workspaceId))
      if (reservationIds == null || reservationIds.contains(c.reservationId))
        if (billedOn(c.chargeId) case (:final invoice, :final line))
          RentalOnInvoice(
            chargeId: c.chargeId,
            reservationId: c.reservationId,
            memberId: c.memberId,
            place: books.place(c.place),
            startsAt: _startOf(c),
            endsAt: _endOf(c),
            amountCents: c.quote.amountMinor,
            cancelled: !counts(c),
            invoiceId: invoice.id,
            invoiceNumber: invoice.number,
            lineId: line.lineId,
            credited: _credited(invoice.id, line),
          ),
  ];
}
