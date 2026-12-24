// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Leipzig space's money and requests: a monthly bill per member with
// no VAT (the space is a small business exempt under § 19 UStG), the
// transfers that paid them, Ada's bill of this month still open — the one
// Me › Home names beside what she owes nobody at home — and her request
// for two more half-days, waiting for Jonas.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/events/domain/event_decision.dart';
import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/service_item.dart';
import '../../time/calendar_days.dart';
import '../data/book_profile_repository.dart' show demoTaxReference;
import '../data/demo_money.dart';
import '../data/event_repository.dart';
import 'demo_history_seed.dart' show demoMembershipLine;
import 'demo_second_space_seed.dart';

/// The month's fee of each member who has one, in cents.
const _fees = {
  'de-member-jonas': 0,
  'de-member-lena': 19000,
  'de-member-mehmet': 9500,
  'member-1': 9500,
};

/// What a full membership costs a month: a smaller fee is that part of it.
const _fullFeeCents = 19000;

/// #4492 — ONE price rule, as the first space's (#3601): the fee bands the
/// members' plan fee and the live statement read are the fees the invoices
/// charge (a 50 % plan as Mehmet's, a full plan as Lena's), so a member's
/// plan, statement and invoice say one amount. The store's default bands
/// (150 / 250) are another space's prices.
void _alignLeipzigBandsWithFees(DemoMoney money) {
  for (final (index, member) in [(1, 'de-member-mehmet'), (2, 'de-member-lena')]) {
    money.feeBands[index] = money.feeBands[index].copyWith(feeCents: _fees[member]!);
  }
}

String _nameOf(String memberId) =>
    demoSecondCast.firstWhere((p) => p.memberId == memberId).name;

/// Bills of last month (all paid) and of this month (Ada's open), a
/// pay-per-use bill of Bruno's, and the space's small service list.
void seedLeipzigMoney(DemoMoney money, DateTime now) {
  final thisMonth = DateTime(now.year, now.month);
  final lastMonth = DateTime(now.year, now.month - 1);
  _alignLeipzigBandsWithFees(money);
  money
    ..invoices.clear()
    ..services.clear()
    // #3552 — the practice's services as a stranger reads them: two
    // categories, the sessions with how long they take.
    ..services.addAll(const [
      ServiceItem(
        id: 'de-service-intro',
        workspaceId: demoSecondSpaceId,
        name: 'Erstgespräch',
        priceCents: 4500,
        active: true,
        category: 'Behandlungen',
        durationMinutes: 30,
        description: 'Wir klären Ihr Anliegen und planen die Sitzungen.',
        isPublic: true,
        sortOrder: 1,
      ),
      ServiceItem(
        id: 'de-service-session',
        workspaceId: demoSecondSpaceId,
        name: 'Einzelsitzung',
        priceCents: 8000,
        active: true,
        category: 'Behandlungen',
        durationMinutes: 50,
        description: 'Eine Sitzung unter vier Augen.',
        isPublic: true,
        sortOrder: 2,
      ),
      ServiceItem(
        id: 'de-service-double',
        workspaceId: demoSecondSpaceId,
        name: 'Doppelsitzung',
        priceCents: 15000,
        active: true,
        category: 'Behandlungen',
        durationMinutes: 90,
        description: 'Zwei Sitzungen ohne Pause, für längere Arbeit.',
        isPublic: true,
        sortOrder: 3,
      ),
      ServiceItem(
        id: 'de-service-group',
        workspaceId: demoSecondSpaceId,
        name: 'Gruppenkurs',
        priceCents: 2500,
        active: true,
        category: 'Behandlungen',
        durationMinutes: 60,
        description: 'Kleine Gruppe, höchstens acht Personen.',
        isPublic: true,
        sortOrder: 4,
      ),
      ServiceItem(
        id: 'de-service-coffee',
        workspaceId: demoSecondSpaceId,
        name: 'Kaffee',
        priceCents: 120,
        active: true,
        category: 'Vor Ort',
        sortOrder: 1,
      ),
      ServiceItem(
        id: 'de-service-locker',
        workspaceId: demoSecondSpaceId,
        name: 'Schließfach (Monat)',
        priceCents: 1500,
        active: true,
        category: 'Vor Ort',
        sortOrder: 2,
      ),
    ]);
  var seq = 0;
  String number(DateTime d) =>
      'RE-${d.year}-${(++seq).toString().padLeft(4, '0')}';
  for (final (month, paid) in [(lastMonth, true), (thisMonth, false)]) {
    for (final entry in _fees.entries) {
      if (entry.value == 0) continue;
      final invoice = _invoice(
        'de-inv-${entry.key}-${_period(month)}',
        entry.key,
        number(month),
        month,
        [demoMembershipLine(entry.value, percent: entry.value * 100 ~/ _fullFeeCents)],
      );
      money.invoices.add(invoice);
      _charge(money, invoice, 'Mitgliedschaft');
      // Ada's bill of this month is the one still open.
      if (paid || entry.key != 'member-1') _pay(money, invoice, now);
    }
  }
  // Bruno pays per use: two half-days last month.
  final bruno = _invoice(
    'de-inv-member-2-${_period(lastMonth)}',
    'member-2',
    number(lastMonth),
    DateTime(lastMonth.year, lastMonth.month, 28),
    [const InvoiceLine(label: 'Halbtage', amountCents: 3000)],
  );
  money.invoices.add(bruno);
  _charge(money, bruno, 'Halbtage');
  _pay(money, bruno, now);
}

String _period(DateTime d) => yearMonth(d.year, d.month);

Invoice _invoice(
  String id,
  String member,
  String number,
  DateTime issued,
  List<InvoiceLine> lines,
) {
  final total = lines.fold(0, (s, l) => s + l.amountCents);
  return Invoice(
    id: id,
    workspaceId: demoSecondSpaceId,
    memberId: member,
    number: number,
    issuedAt: issued,
    period: _period(issued),
    title: _period(issued),
    lines: lines,
    totalCents: total,
    // #3294 — the breakdown the server freezes on every invoice (0072).
    vatTotals: vatTotalsOf(
      [for (final l in lines) (amountCents: l.amountCents, vatPercent: l.vatPercent)],
      zeroCategory: 'O',
      reference: demoTaxReference(),
    ),
    currency: 'EUR',
    memberName: _nameOf(member),
    memberAddress: '',
    workspaceName: demoSecondSpaceName,
    workspaceAddress: demoSecondSpaceAddress,
    issuerName: 'Jonas Becker',
    signature: 'demo',
    dueOn: addCalendarDays(issued, 30),
  );
}

void _charge(DemoMoney money, Invoice invoice, String what) =>
    money.ledger.add(
      LedgerEntry(
        id: 'de-charge-${invoice.id}',
        memberId: invoice.memberId,
        kind: LedgerKind.charge,
        category: LedgerCategory.subscription,
        amountCents: invoice.totalCents,
        description: what,
        period: _period(invoice.issuedAt),
        createdAt: invoice.issuedAt,
      ),
    );

/// The transfer that paid [invoice] five days after it was issued (or
/// today, when that is still ahead), and its match.
void _pay(DemoMoney money, Invoice invoice, DateTime now) {
  final day = addCalendarDays(invoice.issuedAt, 5);
  final on = day.isAfter(now) ? now : day;
  final ledgerId = 'de-payment-${invoice.id}';
  money.ledger.add(
    LedgerEntry(
      id: ledgerId,
      memberId: invoice.memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: invoice.totalCents,
      description: 'Überweisung',
      period: _period(invoice.issuedAt),
      createdAt: on,
      occurredOn: on,
    ),
  );
  money.usePayment(ledgerId, invoice.totalCents);
  money.invoiceMatchesStore[invoice.id] = InvoiceMatch(
    invoiceId: invoice.id,
    paidCents: invoice.totalCents,
    resolution: 'exact',
    paymentLedgerId: ledgerId,
    matchedAt: on,
    byName: 'Jonas Becker',
  );
}

/// Ada's request for two more half-days this month, waiting for the
/// owner, and how she joined: her request, confirmed by Jonas.
void seedLeipzigRequests(FakeEventRepository events, DateTime now) {
  events.events
    ..clear()
    ..addAll([
      WorkspaceEvent(
        id: 'de-quota-ada',
        workspaceId: demoSecondSpaceId,
        type: EventType.quota,
        action: EventAction.submitted,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-1',
        payload: {'half_days': 2, 'period': yearMonth(now.year, now.month)},
        status: EventStatus.pending,
        createdAt: now.subtract(const Duration(hours: 4)),
      ),
      WorkspaceEvent(
        id: 'de-join-ada',
        workspaceId: demoSecondSpaceId,
        type: EventType.memberJoin,
        action: EventAction.submitted,
        actorMemberId: 'member-1',
        subjectMemberId: 'member-1',
        payload: const {'reason': 'demo'},
        status: EventStatus.confirmed,
        createdAt: addCalendarDays(now, -90),
        decidedAt: addCalendarDays(now, -89),
      ),
    ]);
  events.decisions.add(
    EventDecision(
      id: 'de-decision-join-ada',
      eventId: 'de-join-ada',
      memberId: 'de-member-jonas',
      accept: true,
      decidedBySystem: false,
      decidedAt: addCalendarDays(now, -89),
    ),
  );
}
