// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Studio Brighton owes its freelance teachers when the Demo starts. Emil earns 25.00 a massage: he gave five last month
// and a sixth was called off too late for anyone else to come, so his statement is 125.00, confirmed and owed by one approved
// bill. Dalia gave two private lessons under her contract, and nobody has said yet what a lesson earns her: her statement is
// the visitor's to make. Every date follows the day the Demo starts on.
import '../../time/calendar_days.dart';
import '../data/demo_money.dart' show demoBrightonDeepTissueId, demoBrightonPrivateLessonId;
import '../data/purchase_repository.dart';
import '../routing/demo_routing_features.dart';
import 'demo_session_seed.dart';
import 'purchasing/demo_purchasing_domain.dart';

/// What one massage earns Emil, in pence.
const demoStudioMassageFee = 2500;

/// What the five massages of last month earn him.
const demoStudioEmilFees = 5 * demoStudioMassageFee;

/// The bill his confirmed statement is owed by, among the studio's purchases.
const demoStudioFeeBillId = 'demo-studio-fee-bill-emil';

/// The first day of the last full month before [today]: the one the statements are for.
DateTime demoStudioFeeMonth(DateTime today) => DateTime(today.year, today.month - 1);

/// The fee Emil's engagement starts with: for every service he gives, by the session.
SessionFeeRule demoStudioFeeRule(DateTime today) => SessionFeeRule(
  id: 'demo-studio-fee-emil',
  engagementId: 'demo-studio-engagement-emil',
  practitionerId: 'demo-studio-emil',
  serviceId: demoBrightonDeepTissueId,
  basis: FeeBasis.session,
  amountMinor: demoStudioMassageFee,
  currency: 'GBP',
  validFrom: demoStudioFeeMonth(today),
);

/// The first [count] days of the month [month] that fall on one of [weekdays].
List<DateTime> _days(DateTime month, Set<int> weekdays, int count) => [
  for (var day = month; day.month == month.month; day = addCalendarDays(day, 1))
    if (weekdays.contains(day.weekday)) day,
].take(count).toList();

/// The sessions the studio's freelance teachers gave, or were to give, last month.
List<GivenSession> demoStudioGivenSessions(DateTime today) {
  final month = demoStudioFeeMonth(today);
  final massages = _days(month, const {DateTime.wednesday, DateTime.thursday}, 6);
  final lessons = _days(month, const {DateTime.monday}, 2);
  return [
    for (final (i, day) in massages.indexed)
      GivenSession(
        id: 'demo-studio-massage-${i + 1}',
        practitionerId: 'demo-studio-emil',
        engagementId: 'demo-studio-engagement-emil',
        serviceId: demoBrightonDeepTissueId,
        startsAt: DateTime(day.year, day.month, day.day, 12),
        minutes: 60,
        state: i == massages.length - 1 ? GivenSessionState.calledOff : GivenSessionState.completed,
        booked: i == massages.length - 1 ? 0 : 1,
        attended: i == massages.length - 1 ? 0 : 1,
        lateCancelled: i == massages.length - 1 ? 1 : 0,
      ),
    for (final (i, day) in lessons.indexed)
      GivenSession(
        id: 'demo-studio-lesson-${i + 1}',
        practitionerId: 'demo-studio-dalia',
        engagementId: 'demo-studio-engagement-dalia-lessons',
        serviceId: demoBrightonPrivateLessonId,
        startsAt: DateTime(day.year, day.month, day.day, 9),
        minutes: 60,
        booked: 1,
        attended: 1,
      ),
  ];
}

/// The one bill Emil's fees of last month are owed by, approved, among the studio's own [purchases].
void seedStudioFeeBill(FakePurchaseRepository purchases, DateTime today) => purchases.addApprovedBill(
  PurchaseDetail(
    summary: PurchaseSummary(
      id: demoStudioFeeBillId,
      kind: PurchaseKind.bill,
      state: PurchaseState.draft,
      category: 'Freelance teachers',
      reference: '',
      currency: 'GBP',
      grossCents: demoStudioEmilFees,
      supplierId: demoStudioEmilSupplier.id,
      receivedOn: DateTime(today.year, today.month),
      originalDate: DateTime(today.year, today.month),
    ),
    revision: 1,
    lines: const [
      PurchaseLine(
        lineNo: 1,
        description: 'Fees of the month',
        grossCents: demoStudioEmilFees,
        recognitionKind: 'operating',
      ),
    ],
    sources: const [],
    supplierName: demoStudioEmilSupplier.name,
    dueOn: addCalendarDays(today, 14),
  ),
  demoStudioEmilSupplier.id,
);
