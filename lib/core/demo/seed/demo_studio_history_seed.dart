// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The years behind Studio Brighton: who came to its classes, who did not and who cancelled, what each customer bought,
// what their passes still hold, and what was invoiced and paid. Everything is worked out from the Demo's day and one fixed
// seed, so two Demos of the same day hold the same years, in a browser and on a device alike. Days are the studio's own
// calendar days and times are minutes of its clock; nobody here knows an instant.
//
// The span runs from 1 January three years back to the day before the Demo's day. That day and what follows belong to the
// timetable. The functions that count it here count a week written by hand beside the tests too
// (test/helpers/demo_studio_written_week.dart), so that anybody can check with a pencil what they say.
import 'dart:math' show max;

import 'package:meta/meta.dart' show visibleForTesting;

import '../data/demo_money.dart' show demoBrightonClasses, demoStudioPilatesMatId, demoStudioYogaFlowId;
import '../demo_space_ids.dart' show demoStudioSpaceId;
import 'demo_class_bookings.dart' show demoInversionsServiceId, demoSessionIdOf;
import 'demo_course_features.dart' show TimetableEntry;
import 'demo_session_facts.dart' show demoSessionCancelHours, demoStudioMovedFriday, demoStudioMovedSaturday;
import 'demo_session_seed.dart' show demoSessionProducts, demoSessionTimetable;
import 'demo_studio_activities.dart' show demoStudioFrenchClassId;
import 'demo_studio_course.dart' show demoStudioCourseServiceId;

/// The currency of everything the studio sells.
const _currency = 'GBP';

/// A moment on the studio's clock: a day and the minutes since its midnight.
typedef DemoStudioMoment = ({DateTime day, int minute});

/// A customer of the studio: from the day they joined, and to the last day they were one when they have left.
typedef DemoStudioCustomer = ({String id, String name, DateTime joined, DateTime? left});

/// What became of a place somebody booked.
enum DemoStudioOutcome {
  came,
  missed,
  cancelledInTime,
  cancelledLate;

  /// Whether the customer cancelled.
  bool get isCancelled => this == cancelledInTime || this == cancelledLate;

  /// Whether the place was theirs to the end: a place cancelled late is given to nobody else and is paid for.
  bool get takesPlace => this != cancelledInTime;
}

/// What the studio sells: one class, a pass of ten, a trial for a first class, and a month of two classes a week.
enum DemoStudioSaleKind { single, pass, trial, membership }

/// The prices of the studio from a day on, in pence.
class DemoStudioPrices {
  const DemoStudioPrices({
    required this.from,
    required this.classes,
    required this.pass,
    required this.trial,
    required this.membership,
  });

  /// The first day they are asked.
  final DateTime from;

  /// One class, by its service.
  final Map<String, int> classes;
  final int pass;
  final int trial;

  /// A month of the membership.
  final int membership;

  /// The price of [kind]; that of one class needs the [service] it is a class of.
  int of(DemoStudioSaleKind kind, [String? service]) => switch (kind) {
    DemoStudioSaleKind.single => classes[service]!,
    DemoStudioSaleKind.pass => pass,
    DemoStudioSaleKind.trial => trial,
    DemoStudioSaleKind.membership => membership,
  };
}

/// A class the studio gave.
class DemoStudioHeldClass {
  const DemoStudioHeldClass({
    required this.id,
    required this.entryId,
    required this.serviceId,
    required this.day,
    required this.startMinute,
    required this.minutes,
    required this.places,
  });
  final String id;

  /// The entry of the timetable it was held for.
  final String entryId;
  final String serviceId;
  final DateTime day;
  final int startMinute;
  final int minutes;
  final int places;

  /// When it began.
  DemoStudioMoment get start => (day: day, minute: startMinute);
}

/// Something a customer bought, at the price of its day.
class DemoStudioSale {
  const DemoStudioSale({
    required this.id,
    required this.customerId,
    required this.kind,
    required this.day,
    required this.validUntil,
    required this.priceMinor,
    this.serviceId,
    this.sessions,
  });
  final String id;
  final String customerId;
  final DemoStudioSaleKind kind;
  final DateTime day;

  /// The last day it pays for a class.
  final DateTime validUntil;
  final int priceMinor;

  /// The class a single sale is for.
  final String? serviceId;

  /// How many classes a pass or a trial holds; null for what is not counted down.
  final int? sessions;
}

/// The invoice of one sale; open while [paidOn] is null.
typedef DemoStudioInvoice = ({
  DemoStudioSale sale,
  String number,
  DateTime issuedOn,
  int totalMinor,
  String currency,
  DateTime? paidOn,
});

/// A place somebody had in a class.
class DemoStudioBooking {
  const DemoStudioBooking({
    required this.held,
    required this.customerId,
    required this.booked,
    required this.placed,
    required this.outcome,
    this.cancelled,
    this.paidBy,
  });
  final DemoStudioHeldClass held;
  final String customerId;

  /// When they asked for the place.
  final DemoStudioMoment booked;

  /// When they had it: later than [booked] for a place taken from the waiting list.
  final DemoStudioMoment placed;
  final DemoStudioOutcome outcome;

  /// When they cancelled, if they did.
  final DemoStudioMoment? cancelled;

  /// What pays for the place. Null only for a place cancelled in time that nothing had been bought for yet.
  final DemoStudioSale? paidBy;

  /// Whether the place was one somebody else gave back.
  bool get fromWaitingList => placed != booked;

  /// The use taken from [paidBy] when the place was booked, and the one given back when it was cancelled in time.
  int get taken => paidBy == null ? 0 : 1;
  int get givenBack => outcome == DemoStudioOutcome.cancelledInTime ? taken : 0;

  /// What it used in the end.
  int get used => taken - givenBack;
}

/// Somebody who asked for a class that was full: when, and whether a place came free for them.
typedef DemoStudioWait = ({DemoStudioHeldClass held, String customerId, DemoStudioMoment since, bool placed});

/// A place in a class of the coming fortnight: [waiting] is where somebody stands in the list of a full class, null for
/// whoever has a place; [paidBy] is the pass that pays for the place, null for one that is still to be paid.
typedef DemoStudioComing = ({DemoStudioHeldClass held, String customerId, int? waiting, DemoStudioSale? paidBy});

/// A day the studio is closed on, and why.
typedef DemoStudioClosure = ({DateTime day, String reason});

/// The sessions sold with passes and trials, and where they are: used, still left, or run out with the pass.
typedef DemoStudioBalance = ({int sold, int used, int left, int ranOut});

/// The figures of some days: the places of the classes held, what became of them, and the money of the sales, in pence.
/// [paidMinor] and [openMinor] are of the invoices issued on those days, [receivedMinor] what came in on them.
typedef DemoStudioCount = ({
  int classes,
  int offered,
  int taken,
  int came,
  int missed,
  int cancelledLate,
  int cancelledInTime,
  int singleSalesMinor,
  int membershipsMinor,
  int invoicedMinor,
  int paidMinor,
  int openMinor,
  int receivedMinor,
});

/// Some of the studio's life, seen on [today]: the facts, each held once, and the figures counted from them.
class DemoStudioHistory {
  DemoStudioHistory({
    required this.today,
    required this.customers,
    required this.classes,
    required this.bookings,
    required this.waits,
    required this.sales,
    required this.invoices,
    this.coming = const [],
  });
  final DateTime today;
  final List<DemoStudioCustomer> customers;

  /// In the order they were held; the [bookings] and [waits] in the order of their classes.
  final List<DemoStudioHeldClass> classes;
  final List<DemoStudioBooking> bookings;
  final List<DemoStudioWait> waits;

  /// In the order of their days, and the [invoices] in the same order.
  final List<DemoStudioSale> sales;
  final List<DemoStudioInvoice> invoices;

  /// Who has a place or waits in the classes from [today] to a fortnight ahead, in the order of the classes. No figure
  /// counts them: they are not over.
  final List<DemoStudioComing> coming;

  /// The classes the [coming] places take, by the pass that pays for them.
  late final Map<DemoStudioSale, int> _comingBySale = () {
    final taken = <DemoStudioSale, int>{};
    for (final c in coming) {
      if (c.paidBy case final sale?) taken[sale] = (taken[sale] ?? 0) + 1;
    }
    return taken;
  }();

  /// How many classes [sale] still pays for once the [coming] places have theirs; null for what is not counted down.
  int? leftToBook(DemoStudioSale sale) =>
      sale.sessions == null ? null : balanceOf(sale).left - (_comingBySale[sale] ?? 0);

  late final Map<DemoStudioSale, DemoStudioInvoice> _invoiceBySale = {for (final i in invoices) i.sale: i};
  late final Map<DemoStudioSale, int> _usedBySale = () {
    final used = <DemoStudioSale, int>{};
    for (final b in bookings) {
      if (b.paidBy case final sale?) used[sale] = (used[sale] ?? 0) + b.used;
    }
    return used;
  }();

  /// The invoice of [sale].
  DemoStudioInvoice invoiceOf(DemoStudioSale sale) => _invoiceBySale[sale]!;

  /// Where the sessions of [sale] are on [today]. What is not counted down holds none.
  DemoStudioBalance balanceOf(DemoStudioSale sale) {
    final sold = sale.sessions ?? 0;
    final used = sale.sessions == null ? 0 : _usedBySale[sale] ?? 0;
    final over = sale.validUntil.isBefore(today);
    return (sold: sold, used: used, left: over ? 0 : sold - used, ranOut: over ? sold - used : 0);
  }

  /// Where the sessions of every pass and trial are on [today].
  DemoStudioBalance balance() => sales.map(balanceOf).fold(
    (sold: 0, used: 0, left: 0, ranOut: 0),
    (sum, b) => (
      sold: sum.sold + b.sold,
      used: sum.used + b.used,
      left: sum.left + b.left,
      ranOut: sum.ranOut + b.ranOut,
    ),
  );

  /// The figures of the days [from] to [until], both included; without them, of everything here.
  DemoStudioCount count({DateTime? from, DateTime? until}) {
    bool inside(DateTime day) => !(from != null && day.isBefore(from)) && !(until != null && day.isAfter(until));
    var held = 0, offered = 0;
    for (final c in classes) {
      if (!inside(c.day)) continue;
      held++;
      offered += c.places;
    }
    final places = {for (final o in DemoStudioOutcome.values) o: 0};
    for (final b in bookings) {
      if (inside(b.held.day)) places[b.outcome] = places[b.outcome]! + 1;
    }
    var once = 0, memberships = 0, paid = 0, open = 0, received = 0;
    for (final i in invoices) {
      if (i.paidOn case final day? when inside(day)) received += i.totalMinor;
      if (!inside(i.issuedOn)) continue;
      if (i.sale.kind == DemoStudioSaleKind.membership) {
        memberships += i.totalMinor;
      } else {
        once += i.totalMinor;
      }
      if (i.paidOn == null) {
        open += i.totalMinor;
      } else {
        paid += i.totalMinor;
      }
    }
    final came = places[DemoStudioOutcome.came]!;
    final missed = places[DemoStudioOutcome.missed]!;
    final late = places[DemoStudioOutcome.cancelledLate]!;
    return (
      classes: held,
      offered: offered,
      taken: came + missed + late,
      came: came,
      missed: missed,
      cancelledLate: late,
      cancelledInTime: places[DemoStudioOutcome.cancelledInTime]!,
      singleSalesMinor: once,
      membershipsMinor: memberships,
      invoicedMinor: once + memberships,
      paidMinor: paid,
      openMinor: open,
      receivedMinor: received,
    );
  }

  /// Every fact as a line of text, to compare two histories.
  @visibleForTesting
  List<String> lines() => [
    for (final c in customers) '$c',
    for (final c in classes) '${c.id} ${c.entryId} ${c.start} ${c.places}',
    for (final b in bookings)
      '${b.held.id} ${b.customerId} ${b.booked} ${b.placed} ${b.outcome.name} ${b.cancelled} ${b.paidBy?.id}',
    for (final w in waits) '${w.held.id} ${w.customerId} ${w.since} ${w.placed}',
    for (final i in invoices)
      '${i.number} ${i.sale.id} ${i.sale.customerId} ${i.sale.kind.name} ${i.issuedOn} ${i.sale.validUntil} '
          '${i.totalMinor} ${i.paidOn}',
    for (final c in coming) '${c.held.id} ${c.customerId} ${c.waiting} ${c.paidBy?.id}',
  ];
}

/// The number of the [nth] invoice of [year] in the studio's series for its classes and passes, which starts again every
/// January. The rooms it hires out and its course are numbered in a series of their own.
@visibleForTesting
String demoStudioInvoiceNumber(int year, int nth) => 'SBC-$year-${'$nth'.padLeft(4, '0')}';

// ---- the studio's calendar

const _minutesPerDay = Duration.minutesPerDay;

/// The calendar day [day] as a count of days, in which adding a day is adding one whatever the clocks do.
int _number(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

/// The calendar day a count of days stands for.
DateTime _dayOf(int number) {
  final d = DateTime.fromMillisecondsSinceEpoch(number * Duration.millisecondsPerDay, isUtc: true);
  return DateTime(d.year, d.month, d.day);
}

/// The first [weekday] on or after [day].
DateTime _firstFrom(DateTime day, int weekday) =>
    DateTime(day.year, day.month, day.day + (weekday - day.weekday) % DateTime.daysPerWeek);

/// Easter Sunday of [year], by the calendar's own reckoning (the Gregorian computus).
DateTime _easter(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final n = h + l - 7 * m + 114;
  return DateTime(year, n ~/ 31, n % 31 + 1);
}

/// The weekdays of [year] the studio is closed on, each with its reason: England's bank holidays, the days from Christmas
/// to New Year, and its training day, the first Wednesday of September.
Map<DateTime, String> _closedDays(int year) {
  final easter = _easter(year);
  final newYear = DateTime(year);
  return {
    // a New Year's Day at a weekend is kept on the Monday after it
    if (newYear.weekday > DateTime.friday) _firstFrom(newYear, DateTime.monday): "New Year's Day"
    else newYear: "New Year's Day",
    DateTime(easter.year, easter.month, easter.day - 2): 'Good Friday',
    DateTime(easter.year, easter.month, easter.day + 1): 'Easter Monday',
    _firstFrom(DateTime(year, 5), DateTime.monday): 'Early May bank holiday',
    if (year == 2023) DateTime(2023, 5, 8): 'Coronation bank holiday', // the coronation, for that year only
    _firstFrom(DateTime(year, 5, 25), DateTime.monday): 'Spring bank holiday',
    _firstFrom(DateTime(year, 8, 25), DateTime.monday): 'Summer bank holiday',
    _firstFrom(DateTime(year, 9), DateTime.wednesday): 'Annual training day',
    // the holidays that replace a Christmas at a weekend are among these too
    for (var day = 25; day <= 31; day++) DateTime(year, 12, day): 'Christmas holidays',
  };
}

/// Every day the studio is closed, seen on [today], in order: from the first year of its history to the end of the next
/// year, with the training it announced for the Wednesday of next week. The history gives no class on them, and the
/// studio's calendar shows them.
List<DemoStudioClosure> demoStudioClosedDays(DateTime today) {
  final training = DateTime(
    today.year,
    today.month,
    today.day - today.weekday + DateTime.daysPerWeek + DateTime.wednesday,
  );
  final days = {
    training: 'Staff training',
    // a holiday on that Wednesday keeps its own name
    for (var year = today.year - 3; year <= today.year + 1; year++) ..._closedDays(year),
  };
  return [for (final MapEntry(:key, :value) in days.entries) (day: key, reason: value)]
    ..sort((a, b) => a.day.compareTo(b.day));
}

// ---- the prices

/// The prices of the studio over the years behind [today], the oldest first: they rose on the first of January of the last
/// two years, to what the studio asks today.
@visibleForTesting
List<DemoStudioPrices> demoStudioPriceList(DateTime today) {
  final products = demoSessionProducts[demoStudioSpaceId]!;
  int priceOf(String id) => products.singleWhere((p) => p.id == id).priceMinor;
  return [
    DemoStudioPrices(
      from: DateTime(today.year - 3),
      classes: const {demoStudioYogaFlowId: 1000, demoStudioPilatesMatId: 1200},
      pass: 10000,
      trial: 1000,
      membership: 4900,
    ),
    DemoStudioPrices(
      from: DateTime(today.year - 2),
      classes: const {demoStudioYogaFlowId: 1100, demoStudioPilatesMatId: 1300},
      pass: 11000,
      trial: 1200,
      membership: 5400,
    ),
    DemoStudioPrices(
      from: DateTime(today.year - 1),
      classes: {for (final c in demoBrightonClasses) c.id: c.priceCents},
      pass: priceOf('demo-studio-product-ten'),
      trial: priceOf('demo-studio-product-trial'),
      membership: _membershipPrice,
    ),
  ];
}

/// What a month of the membership cost at the end. It is no longer sold, so no catalogue holds it.
const _membershipPrice = 5900;

/// The classes a membership gives in a week.
const _membershipQuota = 2;

// ---- the customers

/// How a customer lives in the history: when they come and go, in thousandths of the span; how likely they are to want the
/// class of each weekday, Monday to Friday, in thousandths; and how they pay once their trial is used.
class _Habit {
  const _Habit(
    this.key,
    this.name,
    this.joins,
    this.wants, {
    this.leaves,
    this.singles = false,
    this.membership = false,
  });
  final String key;
  final String name;
  final int joins;
  final List<int> wants;
  final int? leaves;

  /// Whether they buy one class at a time, not a pass.
  final bool singles;

  /// Whether they took a membership while the studio sold one.
  final bool membership;
}

/// What a share in thousandths is a share of.
const _all = 1000;

/// Everybody who was a customer in the years behind the studio, in the order they joined.
const _habits = [
  _Habit('hughes', 'Ellie Hughes', 0, [900, 0, 850, 700, 0]),
  _Habit('whitfield', 'Maren Whitfield', 0, [700, 400, 600, 0, 700]),
  _Habit('osei', 'Tobias Osei', 15, [500, 600, 0, 300, 0], leaves: 420),
  _Habit('nakamura', 'Hana Nakamura', 60, [0, 750, 500, 750, 0], membership: true),
  _Habit('bennett', 'Rosalind Bennett', 110, [800, 0, 700, 0, 400], membership: true),
  _Habit('delgado', 'Luca Delgado', 150, [600, 0, 600, 0, 500], leaves: 610),
  _Habit('kowalska', 'Zofia Kowalska', 200, [0, 800, 0, 850, 300]),
  _Habit('ferris', 'Leonard Ferris', 245, [250, 0, 0, 0, 350], singles: true),
  _Habit('marsh', 'Abigail Marsh', 290, [700, 500, 700, 0, 0], leaves: 800),
  _Habit('ibrahim', 'Yusuf Ibrahim', 340, [800, 0, 750, 450, 750]),
  _Habit('pritchard', 'Bronwen Pritchard', 390, [0, 850, 0, 800, 0]),
  _Habit('lindsay', 'Callum Lindsay', 440, [0, 250, 300, 0, 0], leaves: 900, singles: true),
  _Habit('shah', 'Priya Shah', 480, [650, 0, 750, 500, 600]),
  _Habit('okonkwo', 'Ngozi Okonkwo', 520, [750, 700, 0, 650, 0]),
  _Habit('sutton', 'Beth Sutton', 560, [800, 500, 700, 0, 650]),
  _Habit('rahman', 'Imran Rahman', 610, [0, 750, 600, 700, 0]),
  _Habit('winslow', 'Harriet Winslow', 660, [850, 0, 0, 750, 700]),
  _Habit('thackeray', 'Dominic Thackeray', 700, [700, 650, 700, 450, 0]),
  _Habit('ellison', 'Nora Ellison', 740, [0, 800, 0, 850, 650]),
  _Habit('abbott', 'Patrick Abbott', 790, [750, 400, 800, 0, 650]),
  _Habit('mercer', 'Sian Mercer', 840, [700, 700, 650, 700, 0]),
  _Habit('holloway', 'Owen Holloway', 890, [600, 0, 700, 550, 750]),
];

/// Who did not come to the last class they had booked, left, and never paid for it.
const _owing = 'lindsay';

/// The member id of the customer [key].
String _idOf(String key) => 'brighton-customer-$key';

/// The customers of the history seen on [today], in the order they joined.
List<DemoStudioCustomer> demoStudioCustomers(DateTime today) {
  final first = _number(DateTime(today.year - 3));
  final days = _number(today) - first;
  return [
    for (final h in _habits)
      (
        id: _idOf(h.key),
        name: h.name,
        joined: _dayOf(first + days * h.joins ~/ _all),
        left: switch (h.leaves) { final left? => _dayOf(first + days * left ~/ _all), null => null },
      ),
  ];
}

// ---- the span

/// A row of numbers that looks drawn by lot and is the same everywhere. Every product stays below 2^53, so a browser, whose
/// whole numbers are doubles, works out the same row as a device.
class _Lot {
  _Lot(this._state);
  int _state;

  /// The next number from 0 to below [limit].
  int below(int limit) => (_state = _state * 48271 % 2147483647) % limit;

  /// Whether something happens that does in [thousandths] of a thousand cases.
  bool chance(int thousandths) => below(_all) < thousandths;
}

/// How often, in thousandths, a place is cancelled in time, is cancelled too late, or is missed.
const _cancelsInTime = 60, _cancelsLate = 25, _misses = 40;

/// In August fewer people want to come, in thousandths of any other month.
const _august = 650;

/// Days within which an invoice of the studio is to be paid. What somebody bought at the desk is paid there; a class they
/// did not come to is paid on the last of these days.
const demoStudioPaysWithin = 14;

/// The minute of a day from which the studio takes bookings of somebody who joined on it.
const _opens = 8 * 60;

/// Somebody who wants a place in one class, with the minutes before it at which they ask and cancel.
class _Asking {
  _Asking(this.who, this.asks, this.cancels);
  final int who;
  final int asks;
  final int? cancels;

  /// The minutes before the class at which they had a place; null while they wait.
  int? placed;
}

/// The years behind the studio on the day of [now].
DemoStudioHistory demoStudioHistory(DateTime now) => _HistoryBuilder(DateTime(now.year, now.month, now.day)).build();

/// Makes the history class by class, in the order they were held.
class _HistoryBuilder {
  _HistoryBuilder(this.today)
    : customers = demoStudioCustomers(today),
      prices = demoStudioPriceList(today),
      first = _number(DateTime(today.year - 3)),
      end = _number(today);

  final DateTime today;
  final List<DemoStudioCustomer> customers;
  final List<DemoStudioPrices> prices;

  /// The first day of the span and the day after its last.
  final int first, end;

  final _lot = _Lot(3642);
  final _classes = <DemoStudioHeldClass>[];
  final _bookings = <DemoStudioBooking>[];
  final _waits = <DemoStudioWait>[];
  final _sales = <DemoStudioSale>[];

  /// When each sale was paid; a sale that is not here is open.
  final _paid = <DemoStudioSale, DateTime>{};

  /// By customer: whether their first class is behind them, the pass they hold, and the uses taken of each pass.
  late final _started = List.filled(customers.length, false);
  late final _pass = List<DemoStudioSale?>.filled(customers.length, null);
  final _usedOf = <DemoStudioSale, int>{};

  /// The memberships by customer and month, and the classes each customer took with one in the week that is being made.
  final _memberships = <(int, int, int), DemoStudioSale>{};
  late final _usedInWeek = List.filled(customers.length, 0);

  late final _joined = [for (final c in customers) _number(c.joined)];
  late final _left = [
    for (final c in customers)
      if (c.left case final left?) _number(left) else end,
  ];

  /// How far ahead people have booked, in days.
  static const _bookedAhead = 14;

  /// Puts the parts together.
  DemoStudioHistory build() {
    final entries = {
      for (final e in demoSessionTimetable(today)[demoStudioSpaceId]!)
        // the class on request began last month and has had nobody yet: its first place is one of the coming days; the
        // French is still to start
        if (!const {demoStudioCourseServiceId, demoInversionsServiceId, demoStudioFrenchClassId}.contains(e.serviceId))
          e.weekday: e,
    };
    final closed = {for (final c in demoStudioClosedDays(today)) _number(c.day)};
    // named as the walk of the timetable names it, so that last week's classes are the same ones on every page
    DemoStudioHeldClass heldOn(TimetableEntry e, DateTime day) => DemoStudioHeldClass(
      id: demoSessionIdOf(e.id, day),
      entryId: e.id,
      serviceId: e.serviceId,
      day: day,
      startMinute: e.startMinute,
      minutes: e.durationMinutes,
      places: e.capacity,
    );
    _sellMemberships();
    for (var number = first; number < end; number++) {
      final day = _dayOf(number);
      if (day.weekday == DateTime.monday) _usedInWeek.fillRange(0, customers.length, 0);
      final e = entries[day.weekday];
      if (e == null || closed.contains(number)) continue;
      final held = heldOn(e, day);
      _classes.add(held);
      _fill(held, number);
    }
    _leaveOneUnpaid();
    final coming = <DemoStudioComing>[];
    for (var number = end; number <= end + _bookedAhead; number++) {
      final day = _dayOf(number);
      final e = entries[day.weekday];
      // the Friday class of next week is given on the Saturday after it
      final on = day == demoStudioMovedFriday(today) ? demoStudioMovedSaturday(today) : day;
      if (e == null || closed.contains(number) || closed.contains(_number(on))) continue;
      _book(coming, heldOn(e, day), on);
    }
    final sales = _inOrder(_sales);
    return DemoStudioHistory(
      today: today,
      customers: customers,
      classes: _classes,
      bookings: _bookings,
      waits: _waits,
      sales: sales,
      invoices: demoStudioInvoicesOf(sales, _paid),
      coming: coming,
    );
  }

  /// The numbers the coming places are drawn from: a row of their own, so that they change nothing behind them.
  final _ahead = _Lot(5386);

  /// The classes the coming places took of each pass.
  final _bookedOf = <DemoStudioSale, int>{};

  /// Whether a coming class was filled to its last place, with somebody waiting.
  bool _full = false;

  /// Who has booked the coming class [held], given on the day [on], each with the pass that pays for it.
  void _book(List<DemoStudioComing> coming, DemoStudioHeldClass held, DateTime on) {
    for (final (n, who) in _bookingFor(held).indexed) {
      final waits = n >= held.places;
      coming.add((
        held: held,
        customerId: customers[who].id,
        waiting: waits ? n - held.places + 1 : null,
        paidBy: waits ? null : _payAhead(who, on),
      ));
    }
  }

  /// Who wants to come to the coming class [held], in the order they booked: about as many as come to it otherwise. The
  /// first small class from the day after tomorrow on is full, and somebody waits for a place in it.
  List<int> _bookingFor(DemoStudioHeldClass held) {
    final summer = held.day.month == DateTime.august;
    final booking = <int>[], others = <int>[];
    for (final (who, h) in _habits.indexed) {
      if (customers[who].left != null) continue;
      final wants = h.wants[held.day.weekday - 1];
      (_ahead.chance(summer ? wants * _august ~/ _all : wants) ? booking : others).add(who);
    }
    final fills = !_full && held.serviceId == demoStudioPilatesMatId && _number(held.day) >= end + 2;
    if (!fills) return booking;
    _full = true;
    return [...booking, ...others.take(max(0, held.places + 1 - booking.length))];
  }

  /// The pass that pays for a class [who] booked on the day [on], with this class taken of it; null where none has one left.
  DemoStudioSale? _payAhead(int who, DateTime on) {
    final pass = _passFor(who, on);
    if (pass == null) return null;
    final booked = _bookedOf[pass] ?? 0;
    if ((_usedOf[pass] ?? 0) + booked >= pass.sessions!) return null;
    _bookedOf[pass] = booked + 1;
    return pass;
  }

  /// The prices of [day].
  DemoStudioPrices _pricesOn(DateTime day) => prices.lastWhere((p) => !p.from.isAfter(day));

  /// Sells [kind] to the customer [who] on [day], valid for [days] days, that one included.
  DemoStudioSale _sell(
    int who,
    DemoStudioSaleKind kind,
    DateTime day, {
    required int days,
    String? service,
    int? sessions,
  }) {
    final sale = DemoStudioSale(
      id: 'demo-studio-sale-${kind.name}-${_compact(day)}-${_habits[who].key}',
      customerId: customers[who].id,
      kind: kind,
      day: day,
      validUntil: _dayOf(_number(day) + days - 1),
      priceMinor: _pricesOn(day).of(kind, service),
      serviceId: service,
      sessions: sessions,
    );
    _sales.add(sale);
    return sale;
  }

  /// The memberships, by the calendar month: on sale from March two years back to the end of last year. Whoever has the
  /// habit takes one from the first month they are a customer all through, and pays it on its first day.
  void _sellMemberships() {
    for (final (who, h) in _habits.indexed) {
      if (!h.membership) continue;
      for (var month = DateTime(today.year - 2, 3), next = month; month.year < today.year; month = next) {
        next = DateTime(month.year, month.month + 1);
        if (customers[who].joined.isAfter(month) || _left[who] < _number(next)) continue;
        final sale = _sell(who, DemoStudioSaleKind.membership, month, days: _number(next) - _number(month));
        _paid[sale] = month;
        _memberships[(who, month.year, month.month)] = sale;
      }
    }
  }

  /// The membership that still gives [who] a class on [day].
  DemoStudioSale? _membershipFor(int who, DateTime day) =>
      _usedInWeek[who] < _membershipQuota ? _memberships[(who, day.year, day.month)] : null;

  /// Who asks for [held], on the day [number], in the order they ask.
  List<_Asking> _demand(DemoStudioHeldClass held, int number) {
    // no two things happen in the same minute, so that the order they happen in is never in doubt
    final minutes = <int>{};
    int free(int minute) {
      var at = minute;
      while (!minutes.add(at)) {
        at--;
      }
      return at;
    }

    const deadline = demoSessionCancelHours * 60;
    final asking = <_Asking>[];
    for (final (who, h) in _habits.indexed) {
      if (number < _joined[who] || number > _left[who]) continue;
      final wants = h.wants[held.day.weekday - 1];
      if (!_lot.chance(held.day.month == DateTime.august ? wants * _august ~/ _all : wants)) continue;
      // the two classes of a membership are all its holder comes to in a week
      final month = _memberships[(who, held.day.year, held.day.month)];
      if (month != null && _usedInWeek[who] >= _membershipQuota) continue;
      final longest = (number - _joined[who]) * _minutesPerDay + held.startMinute - _opens;
      const soonest = 13 * 60;
      final latest = longest < 6 * _minutesPerDay ? longest : 6 * _minutesPerDay;
      final asks = free(latest <= soonest ? latest : soonest + _lot.below(latest - soonest));
      final fate = _lot.below(_all);
      int? cancels;
      if (fate < _cancelsInTime && asks > deadline + 100) {
        // most cancel in the last half day in which they may
        final early = asks - deadline - 50;
        cancels = free(deadline + 50 + _lot.below(early < deadline ? early : deadline));
      } else if (fate >= _cancelsInTime && fate < _cancelsInTime + _cancelsLate && asks > deadline) {
        cancels = free(60 + _lot.below(deadline - 60));
      }
      asking.add(_Asking(who, asks, cancels));
    }
    return asking..sort((a, b) => b.asks.compareTo(a.asks));
  }

  /// Fills the places of [held], on the day [number]: the first to ask have them, the next wait, and a place given back
  /// in time goes to whoever waits longest.
  void _fill(DemoStudioHeldClass held, int number) {
    const deadline = demoSessionCancelHours * 60;
    final asking = _demand(held, number);
    final givesBack = [
      for (final a in asking)
        if (a.cancels case final at? when at >= deadline) a,
    ]..sort((a, b) => b.cancels!.compareTo(a.cancels!));
    final waiting = <_Asking>[];
    var taken = 0, next = 0;
    // what is given back before [minute] minutes before the class
    void giveBackUntil(int minute) {
      while (next < givesBack.length && givesBack[next].cancels! > minute) {
        final a = givesBack[next++];
        if (a.placed == null || a.placed! <= a.cancels!) continue; // still waiting then: they wait on
        if (waiting.isEmpty) {
          taken--;
        } else {
          waiting.removeAt(0).placed = a.cancels;
        }
      }
    }

    final waited = <_Asking>[];
    for (final a in asking) {
      giveBackUntil(a.asks);
      if (taken < held.places) {
        a.placed = a.asks;
        taken++;
      } else {
        waiting.add(a);
        waited.add(a);
      }
    }
    giveBackUntil(0);
    for (final a in waited) {
      _waits.add((
        held: held,
        customerId: customers[a.who].id,
        since: _before(held, number, a.asks),
        placed: a.placed != null,
      ));
    }
    for (final a in asking) {
      if (a.placed != null) _settle(held, number, a);
    }
  }

  /// The moment [minutes] before [held], which is on the day [number].
  DemoStudioMoment _before(DemoStudioHeldClass held, int number, int minutes) {
    final at = number * _minutesPerDay + held.startMinute - minutes;
    return (day: _dayOf(at ~/ _minutesPerDay), minute: at % _minutesPerDay);
  }

  /// What becomes of the place [a] had in [held], and what pays for it.
  void _settle(DemoStudioHeldClass held, int number, _Asking a) {
    final who = a.who;
    // whoever got the place after the moment they would have cancelled at comes
    final cancels = a.cancels != null && a.cancels! < a.placed! ? a.cancels : null;
    var outcome = switch (cancels) {
      null => _lot.chance(_misses) ? DemoStudioOutcome.missed : DemoStudioOutcome.came,
      >= demoSessionCancelHours * 60 => DemoStudioOutcome.cancelledInTime,
      _ => DemoStudioOutcome.cancelledLate,
    };
    final pass = _passFor(who, held.day);
    final member = _membershipFor(who, held.day);
    DemoStudioSale? paidBy = member ?? pass;
    if (outcome == DemoStudioOutcome.cancelledInTime) {
      // what they had bought by the day they booked gave a use and had it back; otherwise nothing was bought for it
      if (paidBy != null && paidBy.day.isAfter(_before(held, number, a.asks).day)) paidBy = null;
    } else if (paidBy == null) {
      paidBy = _buyFor(held, number, who, came: outcome == DemoStudioOutcome.came);
      // a trial and a pass are bought at the desk before the class, so their customer came
      if (paidBy.sessions != null) outcome = DemoStudioOutcome.came;
    }
    if (outcome != DemoStudioOutcome.cancelledInTime) _use(who, paidBy!);
    _bookings.add(
      DemoStudioBooking(
        held: held,
        customerId: customers[who].id,
        booked: _before(held, number, a.asks),
        placed: _before(held, number, a.placed!),
        outcome: outcome,
        cancelled: switch (cancels) { final at? when outcome.isCancelled => _before(held, number, at), _ => null },
        paidBy: paidBy,
      ),
    );
  }

  /// What [who] buys for [held], on the day [number], with nothing left that pays for it: a trial for a first class, then
  /// one class or a pass, whichever is their habit. One class is paid at the desk by whoever [came], later by the others.
  DemoStudioSale _buyFor(DemoStudioHeldClass held, int number, int who, {required bool came}) {
    if (!_started[who]) return _sellPass(who, DemoStudioSaleKind.trial, held.day);
    if (!_habits[who].singles) return _sellPass(who, DemoStudioSaleKind.pass, held.day);
    final sale = _sell(who, DemoStudioSaleKind.single, held.day, days: 1, service: held.serviceId);
    final paid = came ? number : number + demoStudioPaysWithin;
    if (paid < end) _paid[sale] = _dayOf(paid);
    return sale;
  }

  /// Counts one class of [who] against [sale].
  void _use(int who, DemoStudioSale sale) {
    _started[who] = true;
    if (sale.kind == DemoStudioSaleKind.membership) {
      _usedInWeek[who]++;
    } else {
      _usedOf[sale] = (_usedOf[sale] ?? 0) + 1;
    }
  }

  /// The pass of [who] that still pays for a class on [day].
  DemoStudioSale? _passFor(int who, DateTime day) => switch (_pass[who]) {
    final p? when !p.validUntil.isBefore(day) && (_usedOf[p] ?? 0) < p.sessions! => p,
    _ => null,
  };

  /// The pass and the trial the studio sells, looked up once for the hundreds sold.
  late final _products = {
    for (final kind in [DemoStudioSaleKind.trial, DemoStudioSaleKind.pass]) kind: demoStudioProductOf(kind),
  };

  /// Sells [who] a pass or a trial as the studio's products have it, paid at the desk on [day].
  DemoStudioSale _sellPass(int who, DemoStudioSaleKind kind, DateTime day) {
    final product = _products[kind]!;
    final sale = _sell(who, kind, day, days: product.days, sessions: product.sessions);
    _paid[sale] = day;
    return _pass[who] = sale;
  }

  /// Whoever left owing did not come to the last class they had booked, and its invoice is still open.
  void _leaveOneUnpaid() {
    final at = _bookings.lastIndexWhere(
      (b) => b.customerId == _idOf(_owing) && b.paidBy?.kind == DemoStudioSaleKind.single,
    );
    final b = _bookings[at];
    _bookings[at] = DemoStudioBooking(
      held: b.held,
      customerId: b.customerId,
      booked: b.booked,
      placed: b.placed,
      outcome: DemoStudioOutcome.missed,
      paidBy: b.paidBy,
    );
    _paid.remove(b.paidBy);
  }
}

/// How many classes the pass or the trial [kind] holds and for how many days, as the studio sells it.
({int sessions, int days}) demoStudioProductOf(DemoStudioSaleKind kind) {
  final id = kind == DemoStudioSaleKind.trial ? 'demo-studio-product-trial' : 'demo-studio-product-ten';
  final product = demoSessionProducts[demoStudioSpaceId]!.singleWhere((p) => p.id == id);
  return (sessions: product.sessions!, days: product.validityDays!);
}

/// [day] as eight digits, for an id.
String _compact(DateTime day) => '${day.year * 10000 + day.month * 100 + day.day}';

/// [sales] in the order of their days; those of one day stay in the order they were made.
List<DemoStudioSale> _inOrder(List<DemoStudioSale> sales) {
  final made = sales.indexed.toList()
    ..sort((a, b) {
      final day = a.$2.day.compareTo(b.$2.day);
      return day != 0 ? day : a.$1.compareTo(b.$1);
    });
  return [for (final (_, sale) in made) sale];
}

/// The invoices of [sales], which are in the order of their days: one each, numbered year by year, with the day it was
/// [paid] on.
@visibleForTesting
List<DemoStudioInvoice> demoStudioInvoicesOf(List<DemoStudioSale> sales, Map<DemoStudioSale, DateTime> paid) {
  final counted = <int, int>{};
  return [
    for (final s in sales)
      (
        sale: s,
        number: demoStudioInvoiceNumber(s.day.year, counted.update(s.day.year, (n) => n + 1, ifAbsent: () => 1)),
        issuedOn: s.day,
        totalMinor: s.priceMinor,
        currency: _currency,
        paidOn: paid[s],
      ),
  ];
}
