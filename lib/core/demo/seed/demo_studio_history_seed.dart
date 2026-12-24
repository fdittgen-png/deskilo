// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The years behind Studio Brighton: who came to its classes, who did not and who cancelled, what each customer bought,
// what their passes still hold, and what was invoiced and paid. Everything is worked out from the Demo's day and one fixed
// seed, so two Demos of the same day hold the same years, in a browser and on a device alike. Days are the studio's own
// calendar days and times are minutes of its clock; nobody here knows an instant.
//
// The span runs from 1 January three years back to the day before the Demo's day. That day and what follows belong to the
// timetable. One week written by hand (demoStudioWrittenWeek) stands beside it, counted by the same functions, so that
// anybody can check with a pencil what those functions say.
import 'package:meta/meta.dart' show visibleForTesting;

import '../data/demo_money.dart' show demoBrightonClasses, demoStudioPilatesMatId, demoStudioYogaFlowId;
import '../demo_space_ids.dart' show demoStudioSpaceId;
import 'demo_session_facts.dart' show demoSessionCancelHours;
import 'demo_session_seed.dart' show demoSessionProducts, demoSessionTimetable;
import 'demo_studio_course.dart' show demoStudioCourseEntryId;

/// The currency of everything the studio sells.
const demoStudioCurrency = 'GBP';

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
      '${i.number} ${i.sale.id} ${i.sale.customerId} ${i.sale.kind.name} ${i.issuedOn} ${i.sale.validUntil} ${i.totalMinor} '
          '${i.paidOn}',
  ];
}

/// The number of the [nth] invoice of [year] in the studio's series for its classes and passes, which starts again every
/// January. The rooms it hires out and its course are numbered in a series of their own.
String demoStudioInvoiceNumber(int year, int nth) => 'SBC-$year-${'$nth'.padLeft(4, '0')}';

// ---- the studio's calendar

const _minutesPerDay = Duration.minutesPerDay;

/// The calendar day [day] as a count of days, in which adding a day is adding one whatever the clocks do.
int _number(DateTime day) => DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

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

/// The weekdays of [year] the studio is closed on: England's bank holidays, the days from Christmas to New Year, and its
/// training day, the first Wednesday of September.
Set<DateTime> _closedDays(int year) {
  final easter = _easter(year);
  final newYear = DateTime(year);
  return {
    // a New Year's Day at a weekend is kept on the Monday after it
    newYear.weekday > DateTime.friday ? _firstFrom(newYear, DateTime.monday) : newYear,
    DateTime(easter.year, easter.month, easter.day - 2),
    DateTime(easter.year, easter.month, easter.day + 1),
    _firstFrom(DateTime(year, 5), DateTime.monday),
    if (year == 2023) DateTime(2023, 5, 8), // the coronation, for that year only
    _firstFrom(DateTime(year, 5, 25), DateTime.monday),
    _firstFrom(DateTime(year, 8, 25), DateTime.monday),
    _firstFrom(DateTime(year, 9), DateTime.wednesday),
    // the holidays that replace a Christmas at a weekend are among these too
    for (var day = 25; day <= 31; day++) DateTime(year, 12, day),
  };
}

// ---- the prices

/// The prices of the studio over the years behind [today], the oldest first: they rose on the first of January of the last
/// two years, to what the studio asks today.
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
typedef _Habit = ({
  String key,
  String name,
  int joins,
  int? leaves,
  List<int> wants,
  bool singles,
  bool membership,
});

const _all = 1000;

/// Everybody who was a customer in the years behind the studio, in the order they joined.
const List<_Habit> _habits = [
  (key: 'hughes', name: 'Ellie Hughes', joins: 0, leaves: null, wants: [900, 0, 850, 700, 0], singles: false, membership: false),
  (key: 'whitfield', name: 'Maren Whitfield', joins: 0, leaves: null, wants: [700, 400, 600, 0, 700], singles: false, membership: false),
  (key: 'osei', name: 'Tobias Osei', joins: 15, leaves: 420, wants: [500, 600, 0, 300, 0], singles: false, membership: false),
  (key: 'nakamura', name: 'Hana Nakamura', joins: 60, leaves: null, wants: [0, 750, 500, 750, 0], singles: false, membership: true),
  (key: 'bennett', name: 'Rosalind Bennett', joins: 110, leaves: null, wants: [800, 0, 700, 0, 400], singles: false, membership: true),
  (key: 'delgado', name: 'Luca Delgado', joins: 150, leaves: 610, wants: [600, 0, 600, 0, 500], singles: false, membership: false),
  (key: 'kowalska', name: 'Zofia Kowalska', joins: 200, leaves: null, wants: [0, 800, 0, 850, 300], singles: false, membership: false),
  (key: 'ferris', name: 'Leonard Ferris', joins: 245, leaves: null, wants: [250, 0, 0, 0, 350], singles: true, membership: false),
  (key: 'marsh', name: 'Abigail Marsh', joins: 290, leaves: 800, wants: [700, 500, 700, 0, 0], singles: false, membership: false),
  (key: 'ibrahim', name: 'Yusuf Ibrahim', joins: 340, leaves: null, wants: [800, 0, 750, 450, 750], singles: false, membership: false),
  (key: 'pritchard', name: 'Bronwen Pritchard', joins: 390, leaves: null, wants: [0, 850, 0, 800, 0], singles: false, membership: false),
  (key: 'lindsay', name: 'Callum Lindsay', joins: 440, leaves: 900, wants: [0, 250, 300, 0, 0], singles: true, membership: false),
  (key: 'shah', name: 'Priya Shah', joins: 480, leaves: null, wants: [650, 0, 750, 500, 600], singles: false, membership: false),
  (key: 'okonkwo', name: 'Ngozi Okonkwo', joins: 520, leaves: null, wants: [750, 700, 0, 650, 0], singles: false, membership: false),
  (key: 'sutton', name: 'Beth Sutton', joins: 560, leaves: null, wants: [800, 500, 700, 0, 650], singles: false, membership: false),
  (key: 'rahman', name: 'Imran Rahman', joins: 610, leaves: null, wants: [0, 750, 600, 700, 0], singles: false, membership: false),
  (key: 'winslow', name: 'Harriet Winslow', joins: 660, leaves: null, wants: [850, 0, 0, 750, 700], singles: false, membership: false),
  (key: 'thackeray', name: 'Dominic Thackeray', joins: 700, leaves: null, wants: [700, 650, 700, 450, 0], singles: false, membership: false),
  (key: 'ellison', name: 'Nora Ellison', joins: 740, leaves: null, wants: [0, 800, 0, 850, 650], singles: false, membership: false),
  (key: 'abbott', name: 'Patrick Abbott', joins: 790, leaves: null, wants: [750, 400, 800, 0, 650], singles: false, membership: false),
  (key: 'mercer', name: 'Sian Mercer', joins: 840, leaves: null, wants: [700, 700, 650, 700, 0], singles: false, membership: false),
  (key: 'holloway', name: 'Owen Holloway', joins: 890, leaves: null, wants: [600, 0, 700, 550, 750], singles: false, membership: false),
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
  late final _left = [for (final c in customers) c.left == null ? end : _number(c.left!)];

  /// Puts the parts together.
  DemoStudioHistory build() {
    final entries = {
      for (final e in demoSessionTimetable(today)[demoStudioSpaceId]!)
        if (e.id != demoStudioCourseEntryId) e.weekday: e,
    };
    final closed = {for (var y = today.year - 3; y <= today.year; y++) ..._closedDays(y).map(_number)};
    _sellMemberships();
    for (var number = first; number < end; number++) {
      final day = _dayOf(number);
      if (day.weekday == DateTime.monday) _usedInWeek.fillRange(0, customers.length, 0);
      final e = entries[day.weekday];
      if (e == null || closed.contains(number)) continue;
      final held = DemoStudioHeldClass(
        id: 'demo-studio-held-${_compact(day)}',
        entryId: e.id,
        serviceId: e.serviceId,
        day: day,
        startMinute: e.startMinute,
        minutes: e.durationMinutes,
        places: e.capacity,
      );
      _classes.add(held);
      _fill(held, number);
    }
    _leaveOneUnpaid();
    final sales = _inOrder(_sales);
    return DemoStudioHistory(
      today: today,
      customers: customers,
      classes: _classes,
      bookings: _bookings,
      waits: _waits,
      sales: sales,
      invoices: _invoicesOf(sales, _paid),
    );
  }

  /// The prices of [day].
  DemoStudioPrices _pricesOn(DateTime day) => prices.lastWhere((p) => !p.from.isAfter(day));

  /// Sells [kind] to the customer [who] on [day], valid for [days] days, that one included.
  DemoStudioSale _sell(int who, DemoStudioSaleKind kind, DateTime day, {required int days, String? service, int? sessions}) {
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
      for (var month = DateTime(today.year - 2, 3); month.year < today.year; month = DateTime(month.year, month.month + 1)) {
        final next = DateTime(month.year, month.month + 1);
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
      final soonest = 13 * 60;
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
      _waits.add((held: held, customerId: customers[a.who].id, since: _before(held, number, a.asks), placed: a.placed != null));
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
      if (!_started[who]) {
        // a first class is paid at the desk on the day, so its customer came
        outcome = DemoStudioOutcome.came;
        paidBy = _sellPass(who, DemoStudioSaleKind.trial, held.day);
      } else if (_habits[who].singles) {
        paidBy = _sell(who, DemoStudioSaleKind.single, held.day, days: 1, service: held.serviceId);
        final paid = outcome == DemoStudioOutcome.came ? number : number + demoStudioPaysWithin;
        if (paid < end) _paid[paidBy] = _dayOf(paid);
      } else {
        outcome = DemoStudioOutcome.came; // they bought the pass at the desk before the class
        paidBy = _sellPass(who, DemoStudioSaleKind.pass, held.day);
      }
    }
    if (outcome != DemoStudioOutcome.cancelledInTime) {
      _started[who] = true;
      if (paidBy!.kind == DemoStudioSaleKind.membership) {
        _usedInWeek[who]++;
      } else {
        _usedOf[paidBy] = (_usedOf[paidBy] ?? 0) + 1;
      }
    }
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

  /// The pass of [who] that still pays for a class on [day].
  DemoStudioSale? _passFor(int who, DateTime day) => switch (_pass[who]) {
    final p? when !p.validUntil.isBefore(day) && (_usedOf[p] ?? 0) < p.sessions! => p,
    _ => null,
  };

  /// Sells [who] a pass or a trial as the studio's products have it, paid at the desk on [day].
  DemoStudioSale _sellPass(int who, DemoStudioSaleKind kind, DateTime day) {
    final product = demoStudioProductOf(kind);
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
@visibleForTesting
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
List<DemoStudioInvoice> _invoicesOf(List<DemoStudioSale> sales, Map<DemoStudioSale, DateTime> paid) {
  final counted = <int, int>{};
  return [
    for (final s in sales)
      (
        sale: s,
        number: demoStudioInvoiceNumber(s.day.year, counted.update(s.day.year, (n) => n + 1, ifAbsent: () => 1)),
        issuedOn: s.day,
        totalMinor: s.priceMinor,
        currency: demoStudioCurrency,
        paidOn: paid[s],
      ),
  ];
}

// ---- the written week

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
@visibleForTesting
DemoStudioHistory demoStudioWrittenWeek() {
  DateTime day(int weekday) => DateTime(_writtenMonday.year, _writtenMonday.month, _writtenMonday.day + weekday - 1);
  final classes = {
    for (final e in demoSessionTimetable(_writtenMonday)[demoStudioSpaceId]!)
      if (e.id != demoStudioCourseEntryId)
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
      customerId: _idOf(who),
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
  final ordered = _inOrder(sales);
  return DemoStudioHistory(
    today: day(DateTime.daysPerWeek + 1),
    customers: [
      for (final h in _habits)
        if (_writtenSales.any((s) => s.$1 == h.key)) (id: _idOf(h.key), name: h.name, joined: _writtenMonday, left: null),
    ],
    classes: classes.values.toList(),
    bookings: bookings,
    waits: const [],
    sales: ordered,
    invoices: _invoicesOf(ordered, paid),
  );
}
