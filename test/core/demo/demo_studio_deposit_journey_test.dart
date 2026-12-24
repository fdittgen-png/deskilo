// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the Demo's massage asks a quarter of its price as a deposit, as 1186 keeps it: booked, the time is held and
// the deposit invoiced; paid in full while held, the appointment is booked; unpaid when the hold ends, the invoice is
// credited in full, the booking cancelled and the time offered again; a second unpaid deposit is refused at the
// business's limit, naming it; moved while unpaid, the massage stays held until the same moment, its invoice unchanged,
// and lapses from its new time (1196). Paid and attended, the remainder is invoiced naming the deposit invoice, the two
// adding up to the price; paid and cancelled late, the deposit is kept as the Demo's business chose (as invoiced, or
// credited and replaced by a cancellation indemnity outside the scope of VAT), and returned by a credit note while
// nothing is chosen or when cancelled in time (1196, 1238).
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_money_seed.dart' show demoFrenchVatRates;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';

void main() {
  // Monday 14 December 2026, 09:00 in Paris; the massages are booked for the Wednesday
  var now = DateTime.utc(2026, 12, 14, 8);
  final wednesday = DateTime(2026, 12, 16);
  late DemoMoney money;
  late DemoSessionBooking book;
  late DemoAppointments appointments;
  late String member;

  setUp(() {
    now = DateTime.utc(2026, 12, 14, 8);
    final fixture = DemoFixture.build();
    member = fixture.actor.memberId;
    money = DemoMoney(clock: () => now)..services.add(demoStudioMassage);
    money.standaloneInvoiceCommands.business = fixture.space(DemoSpaceKey.home).workspaces;
    book = classBook(() => now);
    appointments = DemoAppointments(money, book);
  });

  DateTime at(int hour) => demoAt(2026, 12, 16, hour);

  Future<SessionBookingAnswer> massageAt(int hour, String request) async =>
      (await appointments.book('ws-1', requestId: request, serviceId: demoStudioMassageId, startsAt: at(hour),
          memberId: member)).booking;

  Invoice invoiceOf(SessionBookingAnswer a) => money.invoices.singleWhere((i) => i.id == a.deposit!.invoiceId);

  SessionBookingState stateOf(SessionBookingAnswer a) => book.mineOf(member, workspaceId: 'ws-1', workspaceName: '')
      .singleWhere((b) => b.id == a.bookingId)
      .state;

  test('booked, the massage is held and a quarter of its price invoiced; paid in full, it is booked', () async {
    final held = await massageAt(10, 'r-1');
    expect(held.state, SessionBookingState.held);
    expect(held.heldUntil, now.add(const Duration(minutes: 30)));
    expect(held.deposit!.amountMinor, 1500);
    expect(invoiceOf(held).totalCents, 1500);
    expect(stateOf(held), SessionBookingState.held);

    money.invoiceMatchesStore[held.deposit!.invoiceId] =
        InvoiceMatch(invoiceId: held.deposit!.invoiceId, paidCents: 1500, resolution: 'exact', matchedAt: now);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(stateOf(held), SessionBookingState.booked, reason: 'the settled deposit confirms it');
  });

  test('a deposit lowered by a credit note is paid with the rest, and the credit note alone books nothing', () async {
    final held = await massageAt(10, 'r-1');
    final deposit = invoiceOf(held);
    money.invoices.add(deposit.copyWith(id: 'cn', number: 'CN', totalCents: -500, creditOfInvoiceId: deposit.id));
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(stateOf(held), SessionBookingState.held);
    money.invoiceMatchesStore[deposit.id] =
        InvoiceMatch(invoiceId: deposit.id, paidCents: 1000, resolution: 'exact', matchedAt: now);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(stateOf(held), SessionBookingState.booked);
  });

  test('unpaid when the hold ends, the invoice is credited, the booking cancelled and the time free again', () async {
    final held = await massageAt(10, 'r-1');
    final before = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(before.map((t) => t.startsAt), isNot(contains(at(10))));
    now = now.add(const Duration(minutes: 31));
    final after = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(after.map((t) => t.startsAt), contains(at(10)));
    expect(stateOf(held), SessionBookingState.cancelled);
    final credit = money.invoices.singleWhere((i) => i.creditOfInvoiceId == held.deposit!.invoiceId);
    expect(credit.totalCents, -1500, reason: 'nothing is owed for a lapsed hold');
  });

  test('a second unpaid deposit is refused at the business\'s limit, naming it', () async {
    await massageAt(10, 'r-1');
    await expectLater(
      massageAt(14, 'r-2'),
      throwsA(isA<PostgrestException>()
          .having((e) => e.code, 'code', DkCode.dko08)
          .having((e) => (jsonDecode(e.details! as String) as Map)['reason'], 'reason', 'deposit_pending')
          .having((e) => (jsonDecode(e.details! as String) as Map)['max'], 'max', 1)),
    );
  });

  test('a time whose free cancellation ends before the hold would is not held for a deposit', () async {
    now = DateTime.utc(2026, 12, 15, 23);
    await expectLater(
      massageAt(10, 'r-3'),
      throwsA(isA<PostgrestException>()
          .having((e) => (jsonDecode(e.details! as String) as Map)['reason'], 'reason', 'deposit_too_late')),
    );
  });

  test('#3637 moved while unpaid, the massage is held at its new time until the same moment, then lapses there', () async {
    final held = await massageAt(10, 'r-1');
    final moved = (await appointments.reschedule('ws-1', requestId: 'r-move', bookingId: held.bookingId,
        startsAt: at(14))).booking;
    expect(moved.state, SessionBookingState.held);
    expect(moved.heldUntil, held.heldUntil, reason: 'the hold keeps its end');
    expect(stateOf(held), SessionBookingState.cancelled, reason: 'the old booking gives its time up');
    expect(money.invoices.where((i) => i.totalCents == 1500), hasLength(1), reason: 'the same deposit invoice, no other');
    final day = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(day.map((t) => t.startsAt), contains(at(10)));
    expect(day.map((t) => t.startsAt), isNot(contains(at(14))));
    now = now.add(const Duration(minutes: 31));
    final after = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(after.map((t) => t.startsAt), contains(at(14)), reason: 'unpaid, it lapses from its new time');
    expect(stateOf(moved), SessionBookingState.cancelled);
  });

  /// Books the massage at 10:00 and pays its deposit in full, so that it is booked.
  Future<SessionBookingAnswer> paidMassage() async {
    final held = await massageAt(10, 'r-paid');
    money.invoiceMatchesStore[held.deposit!.invoiceId] =
        InvoiceMatch(invoiceId: held.deposit!.invoiceId, paidCents: 1500, resolution: 'exact', matchedAt: now);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(stateOf(held), SessionBookingState.booked);
    return held;
  }

  Iterable<Invoice> creditsOf(String invoiceId) => money.invoices.where((i) => i.creditOfInvoiceId == invoiceId);

  test('attended, the massage invoices its remainder naming the deposit invoice; the two make its price', () async {
    final held = await paidMassage();
    final deposit = invoiceOf(held);
    now = DateTime.utc(2026, 12, 16, 8, 50); // 09:50 in Paris, ten minutes before it starts
    await book.checkIn('ws-1', requestId: 'r-in', bookingId: held.bookingId);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(appointments.deposits.outcomes.outcomeOf(held.bookingId), isNull, reason: 'nothing before it has ended');
    now = DateTime.utc(2026, 12, 16, 10); // 11:00 in Paris, the hour is over
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    final outcome = appointments.deposits.outcomes.outcomeOf(held.bookingId)!;
    expect(outcome.treatment, 'applied');
    final remainder = money.invoices.singleWhere((i) => i.id == outcome.remainderInvoiceId);
    expect(remainder.totalCents, 4500);
    expect(remainder.currency, deposit.currency);
    expect(deposit.totalCents + remainder.totalCents, demoStudioMassage.priceCents, reason: 'nothing is charged twice');
    // the business is French with no language of its own set, so the words are English: its deposit is arrhes, and the
    // remainder names the deposit invoice as the server does
    expect(deposit.lines.single.label, 'Deposit (arrhes): Massage');
    expect(remainder.lines.single.label, 'Balance: Massage (deposit invoice no. ${deposit.number})');
    expect(creditsOf(deposit.id), isEmpty);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(money.invoices.where((i) => i.totalCents == 4500), hasLength(1), reason: 'said once');
  });

  test('cancelled late, the deposit is kept as invoiced, as the Demo\'s business chose; its time is free', () async {
    final held = await paidMassage();
    now = DateTime.utc(2026, 12, 16, 7); // 08:00 in Paris, after the free cancellation ended at 22:00 the day before
    expect((await book.cancel('ws-1', requestId: 'r-late', bookingId: held.bookingId)).late, isTrue);
    final day = await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(appointments.deposits.outcomes.outcomeOf(held.bookingId)!.treatment, 'kept_invoiced');
    expect(creditsOf(held.deposit!.invoiceId), isEmpty, reason: 'the deposit stays invoiced, the business keeps it');
    expect(invoiceOf(held).totalCents, 1500);
    expect(day.map((t) => t.startsAt), contains(at(10)), reason: 'a cancelled appointment gives its time back');
  });

  test('cancelled late with the indemnity chosen, the deposit is credited and an indemnity outside VAT issued', () async {
    money.vatRates = List.of(demoFrenchVatRates); // the French business's rates, the one outside the scope among them
    appointments.deposits.outcomes.keptTreatment = (_) async => 'indemnity';
    final held = await paidMassage();
    final deposit = invoiceOf(held);
    now = DateTime.utc(2026, 12, 16, 7);
    await book.cancel('ws-1', requestId: 'r-late', bookingId: held.bookingId);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    final outcome = appointments.deposits.outcomes.outcomeOf(held.bookingId)!;
    expect(outcome.treatment, 'indemnity');
    expect(creditsOf(deposit.id).single.totalCents, -1500, reason: 'the deposit itself is credited in full');
    expect(outcome.creditNoteId, creditsOf(deposit.id).single.id);
    final indemnity = money.invoices.singleWhere((i) => i.id == outcome.indemnityInvoiceId);
    // as the server issues it: the deposit's amount, one line at 0 % outside the scope (O) with its reason, for the
    // deposit's person, a new invoice of the series rather than a credit note; the business has no language of its own
    expect(indemnity.totalCents, 1500);
    expect(indemnity.creditOfInvoiceId, isNull);
    expect(indemnity.memberId, deposit.memberId);
    expect(indemnity.number, isNot(deposit.number));
    expect(indemnity.lines.single.label, 'Cancellation indemnity: Massage');
    expect(indemnity.lines.single.vatPercent, 0);
    expect(indemnity.lines.single.vatCategory, 'O');
    final amounts = (indemnity.lines.single.commercial! as CommercialLineV1).amounts;
    expect((amounts.netMinor, amounts.taxMinor, amounts.grossMinor), (1500, 0, 1500));
    final total = indemnity.vatTotals.single;
    expect((total.percent, total.category, total.netCents, total.vatCents), (0.0, 'O', 1500, 0));
    expect(total.exemptionReason, 'Outside the scope of VAT');
    expect(deposit.totalCents + creditsOf(deposit.id).single.totalCents + indemnity.totalCents, 1500,
        reason: 'what the person pays is the deposit, as when it is kept as invoiced');
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(money.invoices.where((i) => i.id != deposit.id && i.totalCents == 1500), hasLength(1), reason: 'said once');
  });

  test('with the indemnity chosen but no rate outside the scope of VAT, the deposit is kept as invoiced', () async {
    appointments.deposits.outcomes.keptTreatment = (_) async => 'indemnity';
    final held = await paidMassage();
    now = DateTime.utc(2026, 12, 16, 7);
    await book.cancel('ws-1', requestId: 'r-late', bookingId: held.bookingId);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(appointments.deposits.outcomes.outcomeOf(held.bookingId)!.treatment, 'kept_invoiced');
    expect(creditsOf(held.deposit!.invoiceId), isEmpty);
  });

  test('cancelled late while no treatment is chosen, the deposit is returned by a credit note', () async {
    appointments.deposits.outcomes.keptTreatment = (_) async => '';
    final held = await paidMassage();
    now = DateTime.utc(2026, 12, 16, 7);
    await book.cancel('ws-1', requestId: 'r-late', bookingId: held.bookingId);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    final outcome = appointments.deposits.outcomes.outcomeOf(held.bookingId)!;
    expect(outcome.treatment, 'returned');
    expect(creditsOf(held.deposit!.invoiceId).single.totalCents, -1500);
    expect(outcome.creditNoteId, creditsOf(held.deposit!.invoiceId).single.id);
  });

  test('cancelled in time, a paid deposit is returned whatever the business chose', () async {
    final held = await paidMassage();
    expect((await book.cancel('ws-1', requestId: 'r-early', bookingId: held.bookingId)).late, isFalse);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(appointments.deposits.outcomes.outcomeOf(held.bookingId)!.treatment, 'returned');
    expect(creditsOf(held.deposit!.invoiceId).single.totalCents, -1500);
  });

  test('moved once paid, the deposit follows the appointment to its new time', () async {
    final held = await paidMassage();
    final moved = (await appointments.reschedule('ws-1', requestId: 'r-move', bookingId: held.bookingId,
        startsAt: at(14))).booking;
    await book.cancel('ws-1', requestId: 'r-early', bookingId: moved.bookingId);
    await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: wednesday);
    expect(appointments.deposits.outcomes.outcomeOf(held.bookingId), isNull, reason: 'the old booking gave it up');
    expect(appointments.deposits.outcomes.outcomeOf(moved.bookingId)!.treatment, 'returned');
    expect(creditsOf(held.deposit!.invoiceId), hasLength(1), reason: 'returned once');
  });
}
