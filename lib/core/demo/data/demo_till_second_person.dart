// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two cases of a second person at the till that the Demo begins with. In Leipzig the mug a customer brought back is
// paid back: 8.90 is above the 5.00 of that business, and the second person who may give money back approved it. In the
// grocer's shop, whose owner works alone, a Saturday closed 12.00 short, above the 10.00 of the shop: nobody else could
// approve it, so the close, the activity log and the audit trail say that it was decided alone.
import '../demo_names.dart';
import '../demo_persona.dart';
import 'demo_till.dart';
import 'demo_till_saturday.dart' show demoSaturdayBefore;
import 'event_repository.dart';
import 'till/demo_till_domain.dart';

const _shortMinor = -1200;
const _floatMinor = 10000;

/// The money of the correction [till] made last given back by transfer in [workspaceId], once [approvedBy], who also may
/// give money back there, had approved it.
Future<void> seedDemoApprovedRefund(DemoTill till, String workspaceId, {required String approvedBy}) async {
  final correction = till.lastReceipt;
  final amount = correction.totalMinor;
  const request = 'demo-second-person-refund';
  await till.drawer?.second.seedApproved(
    TillSecondPersonAsk(
      requestId: request,
      action: TillSecondPersonAction.refund,
      subjectId: correction.id,
      amountMinor: amount,
    ),
    approvedBy,
    (approvalId) => till.refund(
      workspaceId,
      requestId: request,
      correctionId: correction.id,
      parts: [CounterRefundPart(kind: 'other', amountMinor: amount)],
      approvalId: approvalId,
    ),
  );
}

/// The Saturday the grocer closed 12.00 short, alone.
DemoTill seedDemoShopClosedAlone(DemoTill till) {
  final drawer = till.drawer;
  final clock = till.clock;
  if (drawer == null || clock == null) return till;
  drawer.seedClosedDay(
    drawer.seedSession('demo-till-front', _floatMinor),
    countedMinor: _floatMinor + _shortMinor,
    reason: (code: 'coin_dropped', name: 'Coin dropped'),
    businessDate: demoSaturdayBefore(clock()).toIso8601String().substring(0, 10),
    decidedAlone: true,
  );
  return till;
}

/// The entry of that close in the shop's activity log [events], on the Saturday before [now].
void seedDemoShopClosedAloneEntry(FakeEventRepository events, {required DateTime now}) =>
    events.recordSoleDecision(DemoPersona.member.memberId, {
      'what': 'cash_difference',
      'amount_cents': _shortMinor,
      'measured_cents': -_shortMinor,
      'currency': 'EUR',
      'reference': DemoNames.of(DemoName.frontCounter),
      'limit_cents': 1000,
    }, at: demoSaturdayBefore(now).add(const Duration(hours: 9)));

/// What the activity log [events] holds as decided alone at the till.
List<TillDecidedAlone> demoDecidedAloneAtTill(FakeEventRepository events) => [
  for (final e in events.events)
    if (e.type.dbName == 'sole_decision') ?TillDecidedAlone.of(e.payload, at: e.createdAt, memberId: e.actorMemberId),
];
