// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Studio Brighton owes its freelance teachers when the Demo starts. Emil earns 25.00 a massage: he gave five last
// month and a sixth was called off too late for anyone else to come. He also stood in for Dalia at one Pilates Mat, for
// 60 % of what that class was worth. His statement holds them all, confirmed and owed by one approved bill of its total:
// both are reckoned here from the same sessions. Dalia gave two private lessons under her contract, and nobody has said yet
// what a lesson earns her: her statement is the visitor's to make. Every date follows the day the Demo starts on.
import 'package:meta/meta.dart' show visibleForTesting;

import '../../time/calendar_days.dart';
import '../data/demo_money.dart'
    show
        demoBrightonAppointments,
        demoBrightonClasses,
        demoBrightonDeepTissueId,
        demoBrightonPrivateLessonId,
        demoStudioPilatesMatId;
import '../data/purchase_repository.dart';
import '../demo_space_ids.dart' show demoStudioSpaceId;
import 'demo_course_features.dart';
import 'demo_session_seed.dart';
import 'demo_studio_activities.dart' show demoStudioLanguageServices, demoStudioTutorSupplier;
import 'demo_studio_class_worth.dart';
import 'demo_studio_given_by.dart';
import 'demo_studio_history_seed.dart';
import 'purchasing/demo_purchasing_domain.dart';

/// What one massage earns Emil, in pence.
const _massageFee = 2500;

/// What a class he stands in at earns Emil: 60 % of its worth, in hundredths of a percent.
const _standInShare = 6000;

/// The contract Emil gives everything under.
const _emilsEngagement = 'demo-studio-engagement-emil';

/// The bill his confirmed statement is owed by, among the studio's purchases.
@visibleForTesting
const demoStudioFeeBillId = 'demo-studio-fee-bill-emil';

/// The fees Emil's engagement starts with, from the first day of last month on: for a massage by the session, and for a
/// Pilates Mat a share of its worth when he stood in at one.
List<SessionFeeRule> _emilsRules(DemoStudioHistory history) {
  SessionFeeRule rule(String id, String service, FeeBasis basis, {int minor = 0, int? share}) => SessionFeeRule(
    id: id,
    engagementId: _emilsEngagement,
    practitionerId: demoStudioEmilId,
    serviceId: service,
    basis: basis,
    amountMinor: minor,
    sharePoints: share,
    currency: 'GBP',
    validFrom: demoStudioFeeMonth(history.today),
  );
  return [
    rule('demo-studio-fee-emil', demoBrightonDeepTissueId, FeeBasis.session, minor: _massageFee),
    if (demoStudioStandIn(history) != null)
      rule('demo-studio-fee-emil-mat', demoStudioPilatesMatId, FeeBasis.share, share: _standInShare),
  ];
}

/// The sessions the studio's freelance teachers gave, or were to give, in the month before the day of [history].
List<GivenSession> demoStudioGivenSessions(DemoStudioHistory history) => [
  ..._appointments(demoStudioFeeMonth(history.today)),
  if (demoStudioStandIn(history) case final held?) _stoodInAt(history, held),
];

/// Emil's massages and Dalia's private lessons of the month [month].
List<GivenSession> _appointments(DateTime month) {
  final massages = demoStudioMassages(month);
  final lessons = demoStudioDaysOf(month, const {DateTime.monday}, 2);
  return [
    for (final (i, start) in massages.indexed)
      GivenSession(
        id: 'demo-studio-massage-${i + 1}',
        practitionerId: demoStudioEmilId,
        engagementId: _emilsEngagement,
        serviceId: demoBrightonDeepTissueId,
        startsAt: start,
        minutes: demoStudioMassageMinutes,
        state: i == massages.length - 1 ? GivenSessionState.calledOff : GivenSessionState.completed,
        booked: i == massages.length - 1 ? 0 : 1,
        attended: i == massages.length - 1 ? 0 : 1,
        lateCancelled: i == massages.length - 1 ? 1 : 0,
      ),
    for (final (i, day) in lessons.indexed)
      GivenSession(
        id: 'demo-studio-lesson-${i + 1}',
        practitionerId: demoStudioDaliaId,
        engagementId: 'demo-studio-engagement-dalia-lessons',
        serviceId: demoBrightonPrivateLessonId,
        startsAt: DateTime(day.year, day.month, day.day, 9),
        minutes: 60,
        booked: 1,
        attended: 1,
      ),
  ];
}

/// The class [held] as Emil gave it, with the places the bookings of [history] say.
GivenSession _stoodInAt(DemoStudioHistory history, DemoStudioHeldClass held) {
  int places(DemoStudioOutcome outcome) =>
      history.bookings.where((b) => b.held.id == held.id && b.outcome == outcome).length;
  final came = places(DemoStudioOutcome.came), missed = places(DemoStudioOutcome.missed);
  return GivenSession(
    id: held.id,
    practitionerId: demoStudioTeacherOf(history, held.id),
    engagementId: _emilsEngagement,
    serviceId: held.serviceId,
    startsAt: demoStudioStartOf(held),
    minutes: held.minutes,
    // as the server counts them: a place cancelled late is no longer booked, and stands on its own
    booked: came + missed,
    attended: came,
    noShows: missed,
    lateCancelled: places(DemoStudioOutcome.cancelledLate),
  );
}

/// What the session [sessionId] was worth: a class of [history] by the sales that paid for it, an appointment the price it
/// is sold at, whole. Of anything else nobody can say it.
FeeWorth demoStudioSessionWorth(DemoStudioHistory history, String sessionId) {
  for (final g in _appointments(demoStudioFeeMonth(history.today))) {
    if (g.id != sessionId || g.state != GivenSessionState.completed) continue;
    return (minor: demoBrightonAppointments.singleWhere((s) => s.id == g.serviceId).priceCents, missing: const []);
  }
  return demoStudioClassWorth(history, sessionId);
}

/// The books the studio's fees are reckoned from, seen on the day of [history].
@visibleForTesting
FeeBooks demoStudioFeeBooks(DemoStudioHistory history) => FeeBooks(
  currency: 'GBP',
  today: () => history.today,
  sessions: () => demoStudioGivenSessions(history),
  engagements: () => demoPractitionerEngagements[demoStudioSpaceId]!,
  suppliers: () => [
    for (final s in [demoStudioEmilSupplier, demoStudioDaliaSupplier, demoStudioTutorSupplier])
      FeeSupplier(id: s.id, name: s.name),
  ],
  practitionerNames: {for (final p in demoSessionPractitioners[demoStudioSpaceId]!) p.id: p.displayName},
  serviceNames: {
    for (final s in [...demoBrightonClasses, ...demoBrightonAppointments, ...demoStudioLanguageServices]) s.id: s.name,
  },
  bills: InMemoryFeeBills(),
  worthOf: (id) => demoStudioSessionWorth(history, id),
);

/// The rules and the statement the studio starts with, seen on the day of [history]: Emil's fees of last month, confirmed on
/// the first day of this one.
SessionFeeStore demoStudioFees(DemoStudioHistory history) => SessionFeeStore(_emilsRules(history))
  ..keepConfirmed(
    demoStudioFeeBooks(history),
    supplierId: demoStudioEmilSupplier.id,
    month: demoStudioFeeMonth(history.today),
    confirmedAt: DateTime(history.today.year, history.today.month),
    documentId: demoStudioFeeBillId,
  );

/// The one bill Emil's fees of last month are owed by, approved, among the studio's own [purchases]: over the total of the
/// statement the studio starts with.
void seedStudioFeeBill(FakePurchaseRepository purchases, DemoStudioHistory history) {
  final today = history.today, total = demoStudioFees(history).statements.single.totalMinor;
  purchases.addApprovedBill(
    PurchaseDetail(
      summary: PurchaseSummary(
        id: demoStudioFeeBillId,
        kind: PurchaseKind.bill,
        state: PurchaseState.draft,
        category: 'Freelance teachers',
        reference: '',
        currency: 'GBP',
        grossCents: total,
        supplierId: demoStudioEmilSupplier.id,
        receivedOn: DateTime(today.year, today.month),
        originalDate: DateTime(today.year, today.month),
      ),
      revision: 1,
      lines: [
        PurchaseLine(
          lineNo: 1,
          description: 'Fees of the month',
          grossCents: total,
          recognitionKind: 'operating',
        ),
      ],
      sources: const [],
      supplierName: demoStudioEmilSupplier.name,
      dueOn: addCalendarDays(today, 14),
    ),
    demoStudioEmilSupplier.id,
  );
}
