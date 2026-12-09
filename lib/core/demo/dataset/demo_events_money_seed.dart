// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 / #4718 -- the decision waiting when a visitor arrives, and last month's two bills.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/event_repository.dart';
import '../seed/demo_history_seed.dart';
import '../seed/demo_people_seed.dart';
import '../seed/demo_setup_seed.dart';
import 'demo_cast.dart';
import 'demo_dataset_domain.dart';

/// Seeds last month's bills: Ada's settled, Bruno's still open. Two
/// invoices are enough for the archive, the statement and the reminder
/// rules to have something true to say.
/// #1378 — a decision waiting to be made.
///
/// The Events tab of an empty demo says "nothing to decide", which is the
/// one thing a demonstration of a validation workflow must not say. Dov
/// is the cast's pending member (#1374), so his own request to join is
/// the decision that is already there when a visitor arrives.
void seedDemoEvents(FakeEventRepository events, DateTime now) {
  events.events
    ..clear()
    ..add(
      WorkspaceEvent(
        id: 'demo-join-request',
        workspaceId: 'ws-1',
        type: EventType.memberJoin,
        action: EventAction.submitted,
        actorMemberId: 'member-4',
        subjectMemberId: 'member-4',
        payload: const {'reason': 'demo'},
        status: EventStatus.pending,
        createdAt: addCalendarDays(now, -2),
      ),
    );
}

void seedDemoMoney(DemoMoney money, DateTime now) {
  final lastMonth = DateTime(now.year, now.month - 1, 28);
  final period = yearMonth(lastMonth.year, lastMonth.month);
  money.invoices
    ..clear()
    ..addAll([
      _demoInvoice(
        id: 'demo-invoice-ada',
        who: demoCast[0],
        number: demoInvoiceNumber(lastMonth, 1),
        issuedAt: lastMonth,
        period: period,
        totalCents: demoMonthlyCents(18000, lastMonth.year, now),
      ),
      _demoInvoice(
        id: 'demo-invoice-bruno',
        who: demoCast[1],
        number: demoInvoiceNumber(lastMonth, 2),
        issuedAt: lastMonth,
        period: period,
        totalCents: demoMonthlyCents(9000, lastMonth.year, now),
      ),
    ]);
  seedDemoInvoiceSettings(money);
}

Invoice _demoInvoice({
  required String id,
  required DemoPerson who,
  required String number,
  required DateTime issuedAt,
  required String period,
  required int totalCents,
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: who.memberId,
  number: number,
  issuedAt: issuedAt,
  period: period,
  title: period,
  // The line's label is the period itself: this file is pure Dart
  // and has no localizations, and an English sentence would read as
  // English in a French demo. A line a visitor can read in any
  // language is the honest choice here; prose belongs to the
  // journeys (#1378), which have a BuildContext.
  lines: [InvoiceLine(label: period, amountCents: totalCents)],
  totalCents: totalCents,
  currency: 'EUR',
  memberName: who.name,
  memberAddress: '',
  workspaceName: demoSpaceName,
  workspaceAddress: demoSpaceAddress,
  issuerName: 'Ada Lindqvist',
  signature: 'demo',
);
