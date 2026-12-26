// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One week of Studio Brighton written by hand: 52 places offered, 39 taken, of which 36 came, 2 did not and 1 cancelled
// late and was not replaced; 660.00 sold once, one membership of 59.00, 719.00 on the invoices. The functions that count
// the made years of the studio (lib/core/demo/seed/demo_studio_history_seed.dart) count it too, so that anybody can check
// with a pencil what they say.
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoStudioSpaceId;
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart' show demoInversionsServiceId;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoSessionTimetable;
import 'package:deskilo/core/demo/seed/demo_studio_activities.dart' show demoStudioFrenchClassId;
import 'package:deskilo/core/demo/seed/demo_studio_course.dart' show demoStudioCourseServiceId;
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';

/// The Monday of the written week. No bank holiday is near it.
final DateTime _writtenMonday = DateTime(2026, 3, 2);

/// Everything sold in the written week, one line for each sale: to whom, what, for how much, on which weekday, and the
/// weekdays of the classes it paid for. Everybody joined that Monday, so nothing sold earlier is needed to read it.
///
/// Yoga Flow is on Monday (1), Wednesday (3) and Friday (5), Pilates Mat on Tuesday (2) and Thursday (4).
const List<(String who, DemoStudioSaleKind what, int pence, int sold, List<int> classes)> _writtenSales = [
  // three passes of ten, 360.00: 14 of their 30 classes used
  ('hughes', DemoStudioSaleKind.pass, 12000, 1, [1, 2, 3, 4, 5]),
  ('whitfield', DemoStudioSaleKind.pass, 12000, 1, [1, 2, 3, 4, 5]),
  ('nakamura', DemoStudioSaleKind.pass, 12000, 1, [1, 2, 3, 4]),
  // two trials, 30.00: 2 places
  ('shah', DemoStudioSaleKind.trial, 1500, 1, [1]),
  ('rahman', DemoStudioSaleKind.trial, 1500, 3, [3]),
  // twelve single classes of Yoga Flow, 144.00: 12 places
  ('delgado', DemoStudioSaleKind.single, 1200, 1, [1]),
  ('kowalska', DemoStudioSaleKind.single, 1200, 1, [1]),
  ('ferris', DemoStudioSaleKind.single, 1200, 1, [1]),
  ('marsh', DemoStudioSaleKind.single, 1200, 1, [1]),
  ('kowalska', DemoStudioSaleKind.single, 1200, 3, [3]),
  ('ferris', DemoStudioSaleKind.single, 1200, 3, [3]),
  ('osei', DemoStudioSaleKind.single, 1200, 3, [3]),
  ('delgado', DemoStudioSaleKind.single, 1200, 5, [5]),
  ('marsh', DemoStudioSaleKind.single, 1200, 5, [5]),
  ('osei', DemoStudioSaleKind.single, 1200, 5, [5]),
  ('abbott', DemoStudioSaleKind.single, 1200, 5, [5]),
  ('winslow', DemoStudioSaleKind.single, 1200, 5, [5]),
  // nine single classes of Pilates Mat, 126.00: 9 places
  ('ibrahim', DemoStudioSaleKind.single, 1400, 2, [2]),
  ('pritchard', DemoStudioSaleKind.single, 1400, 2, [2]),
  ('okonkwo', DemoStudioSaleKind.single, 1400, 2, [2]),
  ('sutton', DemoStudioSaleKind.single, 1400, 2, [2]),
  ('winslow', DemoStudioSaleKind.single, 1400, 2, [2]),
  ('ibrahim', DemoStudioSaleKind.single, 1400, 4, [4]),
  ('okonkwo', DemoStudioSaleKind.single, 1400, 4, [4]),
  ('ellison', DemoStudioSaleKind.single, 1400, 4, [4]),
  ('thackeray', DemoStudioSaleKind.single, 1400, 4, [4]),
  // 360.00 + 30.00 + 144.00 + 126.00 = 660.00, and one membership of 59.00: 2 places. 14 + 2 + 12 + 9 + 2 = 39
  ('bennett', DemoStudioSaleKind.membership, 5900, 1, [1, 3]),
];

/// The three places of the written week nobody used: two people did not come and one cancelled late, whose place stayed
/// empty. 39 - 3 = 36 came.
const Map<(String who, int weekday), DemoStudioOutcome> _writtenAbsences = {
  ('osei', 3): DemoStudioOutcome.missed,
  ('whitfield', 5): DemoStudioOutcome.missed,
  ('thackeray', 4): DemoStudioOutcome.cancelledLate,
};

/// The single classes of the written week that are still to be paid, 26.00: those their customers did not come to.
const _writtenOpen = {('osei', 3), ('thackeray', 4)};

/// One week of the studio written by hand, apart from the years made here, seen on the Monday after it.
DemoStudioHistory demoStudioWrittenWeek() {
  DateTime day(int weekday) => DateTime(_writtenMonday.year, _writtenMonday.month, _writtenMonday.day + weekday - 1);
  final classes = {
    for (final e in demoSessionTimetable(_writtenMonday)[demoStudioSpaceId]!)
      // the class on request is no class of the week everybody books
      // nor is the French, which starts later
      if (!const {demoStudioCourseServiceId, demoInversionsServiceId, demoStudioFrenchClassId}.contains(e.serviceId))
        e.weekday: DemoStudioHeldClass(
          id: 'demo-studio-written-${e.weekday}',
          entryId: e.id,
          serviceId: e.serviceId,
          day: day(e.weekday),
          startMinute: e.startMinute,
          minutes: e.durationMinutes,
          places: e.capacity,
        ),
  };
  final sales = <DemoStudioSale>[];
  final bookings = <DemoStudioBooking>[];
  final paid = <DemoStudioSale, DateTime>{};
  for (final (who, what, pence, sold, weekdays) in _writtenSales) {
    final counted = what == DemoStudioSaleKind.pass || what == DemoStudioSaleKind.trial;
    final product = counted ? demoStudioProductOf(what) : null;
    final sale = DemoStudioSale(
      id: 'demo-studio-written-${what.name}-$who-$sold',
      customerId: 'brighton-customer-$who',
      kind: what,
      day: day(sold),
      validUntil: switch (what) {
        DemoStudioSaleKind.single => day(sold),
        DemoStudioSaleKind.membership => DateTime(_writtenMonday.year, _writtenMonday.month + 1, 0),
        _ => day(sold + product!.days - 1),
      },
      priceMinor: pence,
      serviceId: what == DemoStudioSaleKind.single ? classes[sold]!.serviceId : null,
      sessions: product?.sessions,
    );
    sales.add(sale);
    if (!_writtenOpen.contains((who, sold)) || what != DemoStudioSaleKind.single) paid[sale] = sale.day;
    for (final weekday in weekdays) {
      final held = classes[weekday]!;
      final outcome = _writtenAbsences[(who, weekday)] ?? DemoStudioOutcome.came;
      // everybody booked on the Monday morning they joined; the one who cancelled did so two hours before the class
      final booked = (day: _writtenMonday, minute: 9 * 60);
      bookings.add(
        DemoStudioBooking(
          held: held,
          customerId: sale.customerId,
          booked: booked,
          placed: booked,
          outcome: outcome,
          cancelled: outcome.isCancelled ? (day: held.day, minute: held.startMinute - 2 * 60) : null,
          paidBy: sale,
        ),
      );
    }
  }
  // in the order of their days, as a history has them
  final ordered = [
    for (var weekday = 1; weekday <= DateTime.daysPerWeek; weekday++)
      for (final s in sales)
        if (s.day.weekday == weekday) s,
  ];
  final buyers = {for (final s in sales) s.customerId};
  return DemoStudioHistory(
    today: day(DateTime.daysPerWeek + 1),
    customers: [
      for (final c in demoStudioCustomers(_writtenMonday))
        if (buyers.contains(c.id)) (id: c.id, name: c.name, joined: _writtenMonday, left: null),
    ],
    classes: classes.values.toList(),
    bookings: bookings,
    waits: const [],
    sales: ordered,
    invoices: demoStudioInvoicesOf(ordered, paid),
  );
}
