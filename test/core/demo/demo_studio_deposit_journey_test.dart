// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the Demo's massage asks a quarter of its price as a deposit, as 1186 keeps it: booked, the time is held and
// the deposit invoiced; paid in full while held, the appointment is booked; unpaid when the hold ends, the invoice is
// credited in full, the booking cancelled and the time offered again; a second unpaid deposit is refused at the
// business's limit, naming it; moved while unpaid, the massage stays held until the same moment, its invoice unchanged,
// and lapses from its new time (1196).
import 'dart:convert' show jsonDecode;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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
    book = DemoSessionBooking(() => now);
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
}
