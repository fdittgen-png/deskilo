// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class of Studio Brighton was worth, on facts written by hand: the shares of a pass, a use given back, a visit by
// membership, a place nobody has paid and the day of ten people the server's own test holds. Then on the week written by
// hand, and on the years the Demo makes: whatever was taken of a sale and what is left of it make its price.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioPilatesMatId;
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/seed/demo_studio_class_worth.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/features/sessions/domain/session_fee_worth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_studio_written_week.dart';

/// The day everything is sold on, a Monday; the classes follow from the next day on.
final _sold = DateTime(2026, 3, 2);

DateTime _day(int n) => DateTime(_sold.year, _sold.month, _sold.day + n);

/// The class of the day [n] days after the sales.
DemoStudioHeldClass _class(int n) => DemoStudioHeldClass(
  id: 'class-$n',
  entryId: 'entry',
  serviceId: demoStudioPilatesMatId,
  day: _day(n),
  startMinute: 12 * 60,
  minutes: 60,
  places: 12,
);

/// A pass of [sessions] at [minor]; without a number of sessions the membership of a month.
DemoStudioSale _pass(String who, int minor, int? sessions) => DemoStudioSale(
  id: 'sale-$who',
  customerId: who,
  kind: sessions == null ? DemoStudioSaleKind.membership : DemoStudioSaleKind.pass,
  day: _sold,
  validUntil: _day(90),
  priceMinor: minor,
  sessions: sessions,
);

/// One place at [minor].
DemoStudioSale _single(String who, int minor) => DemoStudioSale(
  id: 'sale-$who',
  customerId: who,
  kind: DemoStudioSaleKind.single,
  day: _sold,
  validUntil: _day(90),
  priceMinor: minor,
  serviceId: demoStudioPilatesMatId,
);

/// A place in the class of day [n], taken at [placed] minutes of the day of the sales; [back] is when it was given back.
DemoStudioBooking _place(
  int n,
  DemoStudioSale? paidBy, {
  int placed = 9 * 60,
  int? back,
  DemoStudioOutcome outcome = DemoStudioOutcome.came,
}) => DemoStudioBooking(
  held: _class(n),
  customerId: paidBy?.customerId ?? 'nobody-paid',
  booked: (day: _sold, minute: placed),
  placed: (day: _sold, minute: placed),
  outcome: back == null ? outcome : DemoStudioOutcome.cancelledInTime,
  cancelled: back == null ? null : (day: _sold, minute: back),
  paidBy: paidBy,
);

/// The facts of [bookings] and [coming], each sale invoiced but those in [notInvoiced]; none of the invoices is paid.
DemoStudioHistory _facts(
  List<DemoStudioBooking> bookings, {
  List<DemoStudioComing> coming = const [],
  Set<DemoStudioSale> notInvoiced = const {},
}) {
  final sales = {for (final b in bookings) ?b.paidBy, for (final c in coming) ?c.paidBy}.toList();
  return DemoStudioHistory(
    today: _day(30),
    customers: const [],
    classes: [for (final n in {for (final b in bookings) b.held.day.difference(_sold).inDays}) _class(n)],
    bookings: bookings,
    waits: const [],
    sales: sales,
    invoices: demoStudioInvoicesOf([for (final s in sales) if (!notInvoiced.contains(s)) s], const {}),
    coming: coming,
  );
}

/// The worths of the classes of the days [days] in [history].
List<int> _worths(DemoStudioHistory history, List<int> days) => [
  for (final n in days) demoStudioClassWorth(history, 'class-$n').minor,
];

List<FeeWorthGap> _gaps(DemoStudioHistory history, int day) => demoStudioClassWorth(history, 'class-$day').missing;

/// What was taken of every sale of [history] and what is left of it make its price, no share is below nothing, and each
/// share stands in the worth of its class.
void _expectSharesMakeThePrices(DemoStudioHistory history) {
  final shared = demoStudioSalesShared(history);
  final taken = <DemoStudioSale, int>{}, byClass = <String, int>{};
  for (final s in shared.shares) {
    expect(s.minor, greaterThanOrEqualTo(0), reason: s.sale.id);
    taken[s.sale] = (taken[s.sale] ?? 0) + s.minor;
    byClass[s.classId] = (byClass[s.classId] ?? 0) + s.minor;
  }
  for (final s in history.sales) {
    expect(shared.leftOf(s), greaterThanOrEqualTo(0), reason: s.id);
    expect((taken[s] ?? 0) + shared.leftOf(s), s.priceMinor, reason: s.id);
  }
  for (final c in history.classes) {
    expect(demoStudioClassWorth(history, c.id).minor, byClass[c.id] ?? 0, reason: c.id);
  }
}

void main() {
  test('100.00 over three is 33.33, 33.33 and, for the last, 33.34', () {
    final pass = _pass('three', 10000, 3);
    final facts = _facts([_place(1, pass), _place(2, pass), _place(3, pass)]);
    expect(_worths(facts, [1, 2, 3]), [3333, 3333, 3334]);
    expect(demoStudioSalesShared(facts).leftOf(pass), 0);
    _expectSharesMakeThePrices(facts);
  });

  test('the shares follow the order the places were taken in, not the order of the classes', () {
    final pass = _pass('three', 10000, 3);
    // the class of day 1 was booked last, so it takes all that is left
    final facts = _facts([_place(1, pass, placed: 700), _place(2, pass, placed: 600), _place(3, pass, placed: 650)]);
    expect(_worths(facts, [1, 2, 3]), [3334, 3333, 3333]);
  });

  test('a pass of ten at 100.00 used four times is 40.00, and 60.00 are left', () {
    final pass = _pass('ten', 10000, 10);
    final facts = _facts([for (var n = 1; n <= 4; n++) _place(n, pass)]);
    expect(_worths(facts, [1, 2, 3, 4]), [1000, 1000, 1000, 1000]);
    expect(demoStudioSalesShared(facts).leftOf(pass), 6000);
  });

  test('a use given back puts its amount back, and the session it gave back takes it for another class', () {
    final pass = _pass('three', 10000, 3);
    // 33.33 and 33.33 taken, 33.34 left; the second is given back: 66.67 over two is 33.33 for day 3, then 33.34 for day 4
    final facts = _facts([
      _place(1, pass, placed: 600),
      _place(2, pass, placed: 610, back: 620),
      _place(3, pass, placed: 630),
      _place(4, pass, placed: 640),
    ]);
    expect(_worths(facts, [1, 2, 3, 4]), [3333, 0, 3333, 3334]);
    expect(_gaps(facts, 2), isEmpty, reason: 'who cancelled in time owes nothing');
    _expectSharesMakeThePrices(facts);
  });

  test('a place booked where no session was left takes the one that comes back', () {
    final pass = _pass('one', 1500, 1);
    final facts = _facts([_place(1, pass, placed: 600, back: 620), _place(2, pass, placed: 610)]);
    expect(_worths(facts, [1, 2]), [0, 1500]);
    // and where none came back nobody can say what it was worth
    final never = _facts([_place(1, pass, placed: 600), _place(2, pass, placed: 610)]);
    expect(_worths(never, [1, 2]), [1500, 0]);
    expect(_gaps(never, 2), [FeeWorthGap.unreadable]);
  });

  test('a place taken in a coming class is a use too', () {
    final pass = _pass('two', 10001, 2);
    final facts = _facts([_place(1, pass)], coming: [(held: _class(31), customerId: 'two', waiting: null, paidBy: pass)]);
    // 100.01 over two is 50.00, and 50.01 for the last
    expect(_worths(facts, [1, 31]), [5000, 5001]);
    expect(demoStudioSalesShared(facts).leftOf(pass), 0);
  });

  test('a visit by membership has no share and says so beside the places that have one', () {
    final facts = _facts([_place(1, _single('paid', 1400)), _place(1, _pass('member', 5900, null))]);
    expect(demoStudioClassWorth(facts, 'class-1').minor, 1400);
    expect(_gaps(facts, 1), [FeeWorthGap.membership]);
    expect(_gaps(facts, 1).any((g) => g.waits), isFalse);
  });

  test('a place nothing pays for is still to be paid; an invoice still open is not', () {
    final open = _facts([_place(1, _single('invoiced', 1400)), _place(2, null)]);
    expect(open.invoices.single.paidOn, isNull);
    expect(_worths(open, [1, 2]), [1400, 0]);
    expect([_gaps(open, 1), _gaps(open, 2)], [isEmpty, [FeeWorthGap.toPay]]);
    final sale = _single('no-invoice', 1400);
    final none = _facts([_place(1, sale)], notInvoiced: {sale});
    expect([..._worths(none, [1]), ..._gaps(none, 1)], [0, FeeWorthGap.toPay]);
    // who waits for a coming class has no place yet, who has one and no pass has still to pay
    final ahead = _facts(const [], coming: [
      (held: _class(31), customerId: 'a', waiting: null, paidBy: null),
      (held: _class(32), customerId: 'b', waiting: 1, paidBy: null),
    ]);
    expect([_gaps(ahead, 31), _gaps(ahead, 32)], [[FeeWorthGap.toPay], isEmpty]);
  });

  test('a no-show and a late cancellation are worth what their place took', () {
    final pass = _pass('ten', 10000, 10);
    final facts = _facts([
      _place(1, pass, outcome: DemoStudioOutcome.missed),
      _place(2, pass, outcome: DemoStudioOutcome.cancelledLate),
      // nothing had been bought for this one, and a cancelled place owes nothing
      _place(3, null, outcome: DemoStudioOutcome.cancelledLate),
    ]);
    expect(_worths(facts, [1, 2, 3]), [1000, 1000, 0]);
    expect(_gaps(facts, 3), isEmpty);
  });

  test('the day of ten people is worth 149.00', () {
    // four places at 20.00 (80.00), three uses of passes of 230.00 for ten (69.00), three places given freely (0.00)
    final facts = _facts([
      for (var n = 1; n <= 4; n++) _place(1, _single('paid-$n', 2000)),
      for (var n = 5; n <= 7; n++) _place(1, _pass('pass-$n', 23000, 10)),
      for (var n = 8; n <= 10; n++) _place(1, _pass('given-$n', 0, 5)),
    ]);
    expect(demoStudioClassWorth(facts, 'class-1').minor, 14900);
    expect(_gaps(facts, 1), isEmpty);
  });

  test('a class nobody knows is worth 0 and says that nobody can read it', () {
    expect(_gaps(_facts(const []), 9), [FeeWorthGap.unreadable]);
    expect(_worths(_facts(const []), [9]), [0]);
  });

  test('the written week: 468.00 of its sales went into five classes', () {
    final week = demoStudioWrittenWeek();
    // Monday 3 passes at 12.00, a trial 15.00, four singles at 12.00: 99.00, and a membership
    // Tuesday 3 passes 36.00 and five singles at 14.00: 106.00. Wednesday 3 passes, a trial, three singles at 12.00: 87.00
    // Thursday 3 passes and four singles at 14.00: 92.00. Friday 2 passes and five singles at 12.00: 84.00
    expect(
      [for (var n = 1; n <= 5; n++) demoStudioClassWorth(week, 'demo-studio-written-$n').minor],
      [9900, 10600, 8700, 9200, 8400],
    );
    expect(
      [for (var n = 1; n <= 5; n++) demoStudioClassWorth(week, 'demo-studio-written-$n').missing],
      [[FeeWorthGap.membership], isEmpty, [FeeWorthGap.membership], isEmpty, isEmpty],
    );
    _expectSharesMakeThePrices(week);
  });

  test('in the years the Demo makes the shares of a sale and what is left of it make its price', () {
    for (final day in [kTestNow, DateTime(2026), DateTime(2026, 8, 31), DateTime(2027, 3)]) {
      final history = demoStudioHistory(day);
      _expectSharesMakeThePrices(history);
      for (final c in history.classes) {
        final missing = demoStudioClassWorth(history, c.id).missing;
        expect(missing.where((g) => g != FeeWorthGap.membership), isEmpty, reason: '$day ${c.id}');
      }
      // what a used-up pass still held would be a share nobody was given
      final shared = demoStudioSalesShared(history);
      for (final s in history.sales) {
        if (s.sessions != null && history.leftToBook(s) == 0 && history.balanceOf(s).ranOut == 0) {
          expect(shared.leftOf(s), 0, reason: '$day ${s.id}');
        }
      }
    }
  });
}
