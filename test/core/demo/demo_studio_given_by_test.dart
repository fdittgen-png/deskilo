// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one class of last month Emil gave in Dalia's place, on several days the Demo can start on: it is a Pilates Mat somebody
// paid for, away from his massages, and his statement, its bill and the sum of its lines are one amount. Then the rule that
// picks it, on facts written by hand, and a month without such a class.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioPilatesMatId;
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_studio_class_worth.dart';
import 'package:deskilo/core/demo/seed/demo_studio_fees.dart';
import 'package:deskilo/core/demo/seed/demo_studio_given_by.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/features/sessions/domain/session_fee_rules.dart';
import 'package:deskilo/features/sessions/domain/session_fee_worth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_studio_written_week.dart';

/// The days the Demo starts on here: today of the tests, the first of a month, a 31st and two New Year's Days.
final _starts = [
  demoSeedNow,
  demoAt(2026, 6, 1, 10),
  demoAt(2026, 8, 31, 10),
  demoAt(2026, 1, 1, 10),
  demoAt(2027, 1, 1, 10),
];

/// A Pilates Mat of [day] February 2026 at 12:30.
DemoStudioHeldClass _mat(int day) => DemoStudioHeldClass(
  id: 'mat-$day',
  entryId: 'entry',
  serviceId: demoStudioPilatesMatId,
  day: DateTime(2026, 2, day),
  startMinute: 12 * 60 + 30,
  minutes: 45,
  places: 8,
);

/// A place in the class of [day], paid for by a sale of [kind], or by nothing.
DemoStudioBooking _place(int day, DemoStudioSaleKind? kind) {
  final held = _mat(day);
  return DemoStudioBooking(
    held: held,
    customerId: 'who-$day-$kind',
    booked: held.start,
    placed: held.start,
    outcome: DemoStudioOutcome.came,
    paidBy: kind == null
        ? null
        : DemoStudioSale(
            id: 'sale-$day-$kind',
            customerId: 'who-$day-$kind',
            kind: kind,
            day: held.day,
            validUntil: held.day,
            priceMinor: 1400,
            serviceId: demoStudioPilatesMatId,
          ),
  );
}

/// A February with the places of [bookings], seen on 9 March.
DemoStudioHistory _february(List<DemoStudioBooking> bookings) {
  final sales = [for (final b in bookings) ?b.paidBy];
  return DemoStudioHistory(
    today: DateTime(2026, 3, 9),
    customers: const [],
    classes: [for (final day in {for (final b in bookings) b.held.day.day}) _mat(day)],
    bookings: bookings,
    waits: const [],
    sales: sales,
    invoices: demoStudioInvoicesOf(sales, const {}),
  );
}

void main() {
  const single = DemoStudioSaleKind.single, membership = DemoStudioSaleKind.membership;

  for (final now in _starts) {
    test('started on ${demoDateOf(now)}: one class of last month is Emil\'s, and the bill is his statement', () async {
      final fixture = DemoFixture.build(now: now)..revealStudio();
      final history = demoStudioHistoryOf(fixture.space(DemoSpaceKey.studio).money)!;
      final month = DateTime(history.today.year, history.today.month - 1);

      final held = demoStudioStandIn(history)!;
      expect((held.serviceId, held.day.year, held.day.month), (demoStudioPilatesMatId, month.year, month.month));
      for (final massage in demoStudioMassages(month)) {
        final start = demoStudioStartOf(held);
        expect(
          start.isBefore(massage.add(const Duration(hours: 1))) && massage.isBefore(start.add(Duration(minutes: held.minutes))),
          isFalse,
          reason: 'he gives a massage at $massage',
        );
      }
      expect(
        [for (final c in history.classes) if (demoStudioTeacherOf(history, c.id) != demoStudioDaliaId) c.id],
        [held.id],
      );

      final statement = demoStudioFees(history).statements.single;
      final line = statement.lines.singleWhere((l) => l.sessionId == held.id);
      final worth = demoStudioClassWorth(history, held.id).minor;
      expect(worth, greaterThan(0));
      // 60 % of a whole number of pence, rounded once
      expect((line.worthMinor, line.feeMinor), (worth, (worth * 60 / 100).round()));
      final places = [for (final b in history.bookings) if (b.held.id == held.id) b.outcome];
      int of(DemoStudioOutcome outcome) => places.where((o) => o == outcome).length;
      expect(
        (line.booked, line.attended, line.noShows, line.lateCancelled),
        (
          of(DemoStudioOutcome.came) + of(DemoStudioOutcome.missed),
          of(DemoStudioOutcome.came),
          of(DemoStudioOutcome.missed),
          of(DemoStudioOutcome.cancelledLate),
        ),
      );

      // five massages at 25.00 and the class; the bill is owed for exactly that
      final sum = statement.lines.fold(0, (sum, l) => sum + l.feeMinor);
      expect((statement.confirmed, sum), (true, 5 * 2500 + line.feeMinor));
      final owed = await fixture.stores.at(DemoSpaceKey.studio).buying.purchases.fetchPayables(demoStudioSpaceId);
      expect(
        [for (final p in owed) (p.purchase.id, p.purchase.grossCents, p.obligation.remainingCents)],
        [(demoStudioFeeBillId, sum, sum)],
      );
      expect(statement.totalMinor, sum);
    });
  }

  test('the class is the first one somebody paid for that waits for nothing and meets no massage', () {
    // Tuesday the 3rd has a place still to be paid, on Thursday the 5th he gives a massage from 12:00 to 13:00, the 10th had
    // visits by membership alone; the 17th is the first that is left
    final facts = _february([
      _place(3, single),
      _place(3, null),
      _place(5, single),
      _place(10, membership),
      _place(17, single),
      _place(17, membership),
      _place(24, single),
    ]);
    expect(demoStudioStandIn(facts)?.id, 'mat-17');
    expect(demoStudioTeacherOf(facts, 'mat-17'), demoStudioEmilId);
    expect(demoStudioTeacherOf(facts, 'mat-24'), demoStudioDaliaId);
    // 14.00 x 60 % = 8.40, and the visit by membership is not in it
    final line = demoStudioFees(facts).statements.single.lines.singleWhere((l) => l.sessionId == 'mat-17');
    expect((line.worthMinor, line.feeMinor), (1400, 840));
    expect(line.worthMissing, [FeeWorthGap.membership]);
  });

  test('in a month without such a class he stood in for nobody: five massages, 125.00 and one rule', () {
    // the written week is in March, so the February before it has no class at all
    for (final facts in [demoStudioWrittenWeek(), _february([_place(5, single), _place(10, membership)])]) {
      expect(demoStudioStandIn(facts), isNull);
      final fees = demoStudioFees(facts);
      expect([for (final r in fees.rules) r.basis], [FeeBasis.session]);
      expect((fees.statements.single.totalMinor, fees.statements.single.lines.length), (12500, 6));
    }
  });

  test('an appointment is worth its price, whole; what nobody knows is not worth a silent 0', () {
    final facts = demoStudioWrittenWeek();
    expect(demoStudioSessionWorth(facts, 'demo-studio-massage-1').minor, 5500);
    expect(demoStudioSessionWorth(facts, 'demo-studio-lesson-2').minor, 4000);
    expect(demoStudioSessionWorth(facts, 'demo-studio-written-2').minor, 10600);
    for (final id in ['demo-studio-massage-6', 'nobody-knows']) {
      final worth = demoStudioSessionWorth(facts, id);
      expect((worth.minor, worth.missing.single), (0, FeeWorthGap.unreadable), reason: id);
    }
  });
}
