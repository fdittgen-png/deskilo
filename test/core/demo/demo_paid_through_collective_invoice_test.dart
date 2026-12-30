// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is paid through a collective invoice counts as paid in the Demo, by the answers of the server (pgTAP 1541): an appointment
// with a deposit is booked and a pass counts once the collective invoice is paid whole, a part of it changes nothing, a rest that was
// given up counts for a pass and never for an appointment, and a payment that is taken back is gone for each invoice in it.
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/data/money/demo_invoice_standing.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_fulfilments.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments;
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/class_book.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;

void main() {
  group('an appointment with a deposit', () {
    late DateTime now;
    late DemoMoney money;
    late DemoSessionBooking book;
    late DemoAppointments appointments;
    late String member;
    late SessionBookingAnswer held;
    late Invoice deposit;

    setUp(() async {
      now = DateTime.utc(2026, 12, 14, 8);
      final fixture = DemoFixture.build();
      member = fixture.actor.memberId;
      money = DemoMoney(clock: () => now)..services.add(demoStudioMassage);
      money.standaloneInvoiceCommands.business = fixture.space(DemoSpaceKey.home).workspaces;
      book = classBook(() => now);
      appointments = DemoAppointments(money, book);
      held = (await appointments.book('ws-1', requestId: 'r-1', serviceId: demoStudioMassageId,
          startsAt: demoAt(2026, 12, 16, 10), memberId: member)).booking;
      deposit = money.invoices.singleWhere((i) => i.id == held.deposit!.invoiceId);
      // the deposit of 15.00 and another invoice of 85.00, taken into one of 100.00
      money.invoices
        ..add(deposit.copyWith(id: 'other', number: 'OTHER', totalCents: 8500, settledByInvoiceId: 'all'))
        ..add(deposit.copyWith(id: 'all', number: 'ALL', totalCents: 10000, kind: InvoiceKind.settlement));
      money.invoices[money.invoices.indexOf(deposit)] = deposit.copyWith(settledByInvoiceId: 'all');
    });

    /// What came in for the collective invoice so far, and whether its rest was given up; then the appointments are read.
    Future<SessionBookingState> after(int cents, {bool givenUp = false}) async {
      money.invoiceMatchesStore['all'] = InvoiceMatch(invoiceId: 'all', paidCents: cents,
          resolution: cents < 10000 ? 'under_accepted' : 'exact', matchedAt: now, writeoffAt: givenUp ? now : null);
      await appointments.freeTimes('ws-1', serviceId: demoStudioMassageId, day: DateTime(2026, 12, 16));
      return book.mineOf(member, workspaceId: 'ws-1', workspaceName: '').singleWhere((b) => b.id == held.bookingId).state;
    }

    /// What the deposit's invoice says of itself now: paid whole, given up, and the money that came in for it.
    String said() {
      final a = demoPaidAnswer(money, money.invoices.firstWhere((i) => i.id == deposit.id));
      return '${a.whole} ${a.givenUp} ${a.cents} ${a.completedAt == null ? 'no day' : 'a day'}';
    }

    test('a part of the collective invoice changes nothing, the whole of it books the appointment', () async {
      expect(await after(9000), SessionBookingState.held, reason: '90.00 of 100.00 would pay the deposit six times');
      expect(said(), 'false false 0 no day');
      expect(await after(10000), SessionBookingState.booked);
      expect(said(), 'true false 1500 a day', reason: 'with its own amount');
    });

    test('a rest that was given up books no appointment, and counts for a pass', () async {
      expect(await after(9000, givenUp: true), SessionBookingState.held);
      expect(said(), 'false true 0 no day');
    });

    test('taken back, nothing is paid; the hold ends as one that was never paid', () async {
      money.invoiceMatchesStore.remove('all');
      expect(said(), 'false false 0 no day');
      now = now.add(const Duration(minutes: 31));
      expect(await after(9000), SessionBookingState.cancelled);
      expect(money.invoices.where((i) => i.creditOfInvoiceId == deposit.id).single.totalCents, -1500);
      await after(10000);
      expect(said(), 'false false 1500 a day', reason: 'called off: the money that comes late is there and pays for nothing');
    });

    test('through a collective invoice inside another the outer one pays', () async {
      money.invoices.add(deposit.copyWith(id: 'outer', number: 'OUTER', totalCents: 10000, kind: InvoiceKind.settlement));
      final at = money.invoices.indexWhere((i) => i.id == 'all');
      money.invoices[at] = money.invoices[at].copyWith(settledByInvoiceId: 'outer');
      money.invoiceMatchesStore['outer'] =
          InvoiceMatch(invoiceId: 'outer', paidCents: 10000, resolution: 'exact', matchedAt: now);
      expect(said(), 'true false 1500 a day');
    });
  });

  test('where payments are approved, a collective invoice that owes nothing waits for its yes', () async {
    final events = FakeEventRepository();
    final money = await seededMoney(matched: false, events: events);
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: FakeWorkspaceRepository.withWorkspace(),
      money: money,
      now: money.clock,
    );
    final sale = money.invoices.first;
    // An invoice of 60.00 and a credit of 60.00, taken into one collective invoice: whether the invoice counts as paid.
    Future<bool Function()> gathered(String k) async {
      money.invoices
        ..add(sale.copyWith(id: 'sale-$k', number: 'S-$k', totalCents: 6000))
        ..add(sale.copyWith(id: 'credit-$k', number: 'C-$k', totalCents: -6000));
      await money.invoiceCommands.settleInvoices(
        workspaceId: sale.workspaceId,
        memberId: sale.memberId,
        invoiceIds: ['sale-$k', 'credit-$k'],
      );
      return () => demoPaidAnswer(money, money.invoices.firstWhere((i) => i.id == 'sale-$k')).whole;
    }

    // whoever asked does not decide: another member does
    Future<void> decide({required bool accept}) async {
      events.respondingMemberId = 'member-2';
      await events.respond(events.events.last.id, accept: accept);
      events.respondingMemberId = 'member-1';
    }

    expect((await gathered('a'))(), isTrue, reason: 'nobody approves payments: it counts at once');
    money.matchPolicyConfigured = true;
    final agreed = await gathered('b');
    expect(agreed(), isFalse, reason: 'it waits');
    await decide(accept: true);
    expect(agreed(), isTrue);
    final refused = await gathered('c');
    await decide(accept: false);
    expect(refused(), isFalse);
    expect(money.invoices.firstWhere((i) => i.id == 'sale-c').settledByInvoiceId, isNull, reason: 'it stands alone again');
  });

  test('the account asks for a collective invoice once, and not for the invoices in it', () async {
    final money = await seededMoney(matched: false);
    final sale = money.invoices.first;
    Future<(int, int)> account() async {
      final a = await money.accountQueries.fetchMemberAccount(sale.memberId);
      return (a.openTotalCents, a.refundsDueCents);
    }

    final (owed, back) = await account();
    money.invoices
      ..add(sale.copyWith(id: 'one', number: 'ONE', totalCents: 6000, settledByInvoiceId: 'all'))
      ..add(sale.copyWith(id: 'note', number: 'NOTE', totalCents: -1000, settledByInvoiceId: 'all'))
      ..add(sale.copyWith(id: 'all', number: 'ALL', totalCents: 5000, kind: InvoiceKind.settlement));
    expect(await account(), (owed + 5000, back));
    money.invoiceMatchesStore['all'] =
        InvoiceMatch(invoiceId: 'all', paidCents: 5000, resolution: 'exact', matchedAt: DateTime.utc(2026, 12, 14));
    expect(await account(), (owed, back), reason: 'paid: neither the invoice nor its credit note stands open beside it');
  });

  test('the work of a service says what was paid of its invoice, in a collective invoice too', () {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    final paid = demoServiceFulfilments(fixture, DemoSpaceKey.home).paidInCollective!;
    final alone = money.invoices.firstWhere((i) => i.totalCents > 0 && i.settledByInvoiceId == null && !i.isVoided);
    expect(paid(alone), isNull, reason: 'it stands alone: its own payments say it');
    final taken = alone.copyWith(id: 'taken', settledByInvoiceId: 'all');
    money.invoices
      ..add(taken)
      ..add(alone.copyWith(id: 'all', kind: InvoiceKind.settlement));
    expect(paid(taken), 0);
    money.invoiceMatchesStore['all'] =
        InvoiceMatch(invoiceId: 'all', paidCents: taken.totalCents, resolution: 'exact', matchedAt: DateTime.utc(2026, 12, 14));
    expect(paid(taken), taken.totalCents);
  });
}
