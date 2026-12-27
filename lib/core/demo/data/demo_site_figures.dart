// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites side by side out of the Demo's own stores: each figure from the rows its page shows for the whole
// business, put at the site its place stood at on its day. What names no place is not placed, as on the server.
import 'package:timezone/timezone.dart' as tz;

import '../../../features/reservations/domain/reservation.dart';
import '../../../features/sessions/domain/session_resources.dart' show SessionRoom;
import '../../../features/stock/domain/stock_config.dart';
import '../../../features/workspace/domain/bi_query.dart' show BiPeriod;
import '../../../features/workspace/domain/kpi_contract.dart';
import '../../../features/workspace/domain/kpi_session_sales.dart' show sessionsValueKpiId;
import '../../../features/workspace/domain/site.dart';
import '../../../features/workspace/domain/site_figures.dart';
import 'demo_cost_allocation_place.dart';
import 'demo_cost_allocation_repository.dart';
import 'demo_rental_charges.dart';
import 'demo_session_sales.dart';
import 'demo_stock_trace.dart';
import 'floor_plan_repository.dart';
import 'kpi_repositories.dart';
import 'sales_kpi_repository.dart';

/// What the figures of one Demo business are taken from.
typedef DemoSiteSources = ({
  FakeFloorPlanRepository plan,
  List<Site> Function() sites,
  DemoSalesKpiRepository sales,
  List<Reservation> Function() bookings,
  DemoRentalCharges rentals,
  DemoSessionMoney classes,
  Future<List<SessionRoom>> Function() rooms,
  DemoCostAllocationRepository costs,
  DemoCapacityKpiRepository hours,
  /// Null where the business keeps no stock of its own: the figure is a zero then.
  DemoStockTrace? stock,
  Future<List<StockPlaceConfig>> Function() stores,
});

/// Amounts being summed: by figure, currency and site; null is what no site is named for.
typedef _Sums = Map<SiteFigure, Map<String?, Map<String?, num>>>;

/// Answers `site_figures_v1` over the Demo business [open] gives, for the figures [mayRead] names at that moment.
class DemoSiteFigures implements SiteFiguresRepository {
  const DemoSiteFigures({required this.sources, required this.mayRead, required this.zone, required this.now});

  final DemoSiteSources sources;
  final Set<SiteFigure> Function() mayRead;
  final tz.Location zone;

  /// The Demo's clock.
  final DateTime Function() now;

  /// The default site, where a floor that names none stands.
  String? get _home => sources.sites().where((s) => s.isDefault).firstOrNull?.id;

  /// The day of the business at [instant].
  DateTime _dayOf(DateTime instant) {
    final wall = tz.TZDateTime.from(instant, zone);
    return DateTime(wall.year, wall.month, wall.day);
  }

  /// The site of the place [id] on [day]; null when nobody knows the place.
  String? _siteOf(String kind, String id, DateTime day) {
    if (kind == 'site') return id;
    final known = switch (kind) {
      'level' => sources.plan.levels.any((l) => l.id == id),
      'office' => sources.plan.offices.any((o) => o.id == id),
      'desk' => sources.plan.desks.any((d) => d.id == id),
      _ => sources.plan.seats.any((s) => s.id == id),
    };
    return known ? demoResourceSite(sources.plan, kind, id, day) ?? _home : null;
  }

  /// The site [booking] was at on its first day.
  String? _siteOfBooking(Reservation booking) {
    final (kind, id) = switch (booking) {
      Reservation(:final seatId?) => ('seat', seatId),
      Reservation(:final deskId?) => ('desk', deskId),
      Reservation(:final officeId?) => ('office', officeId),
      Reservation(:final levelId?) => ('level', levelId),
      _ => ('', ''),
    };
    return id.isEmpty ? null : _siteOf(kind, id, _dayOf(booking.startsAt));
  }

  @override
  Future<SiteFigures> read(String workspaceId, BiPeriod period) async {
    final open = mayRead();
    if (open.isEmpty) throw const KpiForbidden();
    final months = monthsOf(period);
    final from = tz.TZDateTime(zone, period.year, period.startMonth);
    final to = tz.TZDateTime(zone, period.year, period.startMonth + period.grain.months);
    final _Sums sums = {for (final figure in open) figure: {}};
    final partly = <SiteFigure>{};
    void add(SiteFigure figure, String? currency, String? site, num amount) =>
        ((sums[figure] ??= {})[currency] ??= {}).update(site, (v) => v + amount, ifAbsent: () => amount);

    if (open.contains(SiteFigure.bookings)) await _bookings(months, add);
    if (open.contains(SiteFigure.rentals)) _rentals(from, to, add);
    if (open.contains(SiteFigure.classes) && await _classes(from, to, add)) partly.add(SiteFigure.classes);
    if (open.contains(SiteFigure.costs)) await _costs(workspaceId, months, add);
    if (open.contains(SiteFigure.hours)) await _hours(workspaceId, from, to, add);
    if (open.contains(SiteFigure.goods) && await _goods(workspaceId, add)) partly.add(SiteFigure.goods);

    return SiteFigures(
      fromMonth: months.from,
      toMonth: months.to,
      notOver: to.isAfter(now()),
      sites: [for (final s in sources.sites()) (id: s.id, name: s.name, gone: false)],
      figures: {
        for (final MapEntry(key: figure, value: byCurrency) in sums.entries)
          figure: (
            partly: partly.contains(figure),
            // a figure without any row is a zero of the business
            parts: byCurrency.isEmpty
                ? [_part(figure.isMoney ? sources.sales.currency : null, const {})]
                : [for (final MapEntry(key: currency, value: sites) in byCurrency.entries) _part(currency, sites)],
          ),
      },
    );
  }

  /// The amounts of one currency by site, null being what no site is named for.
  SiteFigurePart _part(String? currency, Map<String?, num> sites) => (
    currency: currency,
    total: sites.values.fold<num>(0, (sum, v) => sum + v),
    notPlaced: sites[null] ?? 0,
    sites: {
      for (final MapEntry(key: site, :value) in sites.entries)
        if (site != null && value != 0) site: value,
    },
  );

  /// The rentals that begin from [from] to [to] and still count.
  void _rentals(DateTime from, DateTime to, void Function(SiteFigure, String?, String?, num) add) {
    final books = sources.rentals.books;
    for (final c in sources.rentals.charges) {
      final starts = books.booking(c.reservationId)?.startsAt ?? c.startsAt;
      if (!sources.rentals.counts(c) || starts.isBefore(from) || !starts.isBefore(to)) continue;
      add(SiteFigure.rentals, books.currency, _siteOf(c.place.kind.name, c.place.id, _dayOf(starts)), c.quote.amountMinor);
    }
  }

  /// The costs of the months at the sites they are placed on or spread over; the rest of the whole is not placed.
  Future<void> _costs(
    String workspaceId,
    ({String from, String to}) months,
    void Function(SiteFigure, String?, String?, num) add,
  ) async {
    final costs = await sources.costs.bySite(workspaceId, fromMonth: months.from, toMonth: months.to);
    costs.sites.forEach((site, minor) => add(SiteFigure.costs, costs.currency, site, minor));
    add(SiteFigure.costs, costs.currency, null, costs.total - costs.sites.values.fold(0, (sum, v) => sum + v));
  }

  /// The bookings on the invoices: a month of a person stands at a site only when all their bookings in it were there.
  Future<void> _bookings(({String from, String to}) months, void Function(SiteFigure, String?, String?, num) add) async {
    final sites = <(String, String), Set<String?>>{};
    for (final b in sources.bookings()) {
      final day = _dayOf(b.startsAt);
      (sites[(b.memberId, monthKeyOf(day))] ??= {}).add(_siteOfBooking(b));
    }
    for (final l in await sources.sales.bookingLines(months.from, months.to)) {
      final at = sites[(l.memberId, l.period)];
      add(SiteFigure.bookings, l.currency, at?.length == 1 ? at!.single : null, l.net);
    }
  }

  /// What the classes held from [from] to [to] were worth, at the place of their room; whether the worth of one is open.
  Future<bool> _classes(DateTime from, DateTime to, void Function(SiteFigure, String?, String?, num) add) async {
    final held = {for (final c in await sources.classes.classes()) c.id: c};
    final rooms = {for (final r in await sources.rooms()) r.name: r.place};
    var isOpen = false;
    for (final f in sources.classes.facts(held)) {
      if (f.metricId != sessionsValueKpiId || f.at.isBefore(from) || !f.at.isBefore(to)) continue;
      final place = rooms[held[f.classId]?.room];
      add(SiteFigure.classes, f.currency, place == null ? null : _siteOf(place.kind, place.id, _dayOf(f.at)), f.minor);
      isOpen |= f.open;
    }
    return isOpen;
  }

  /// The hours used of each floor, a floor that moved in the months counted at each site for its days there.
  Future<void> _hours(
    String workspaceId,
    tz.TZDateTime from,
    tz.TZDateTime to,
    void Function(SiteFigure, String?, String?, num) add,
  ) async {
    tz.TZDateTime at(DateTime day, [int days = 0]) => tz.TZDateTime(zone, day.year, day.month, day.day + days);
    final spans = (await sources.plan.fetchFloorSites(workspaceId)).spans;
    for (final MapEntry(key: floor, value: held) in spans.entries) {
      for (final s in held) {
        final starts = s.from == null || at(s.from!).isBefore(from) ? from : at(s.from!);
        final ends = s.to == null || at(s.to!, 1).isAfter(to) ? to : at(s.to!, 1);
        if (!starts.isBefore(ends)) continue;
        final read = await sources.hours.seatCapacity(workspaceId, from: starts, to: ends, levelId: floor);
        add(SiteFigure.hours, null, s.siteId ?? _home, (read.reservedSeatHours * Duration.secondsPerHour).round());
      }
    }
  }

  /// What lies in the storage places today, where each stands; whether some goods have no known cost.
  Future<bool> _goods(String workspaceId, void Function(SiteFigure, String?, String?, num) add) async {
    final worth = await sources.stock?.valueByPlace(workspaceId);
    if (worth == null) return false;
    final stands = {for (final s in await sources.stores()) s.id: s.standing?.place};
    worth.places.forEach((store, minor) {
      final place = stands[store];
      add(SiteFigure.goods, worth.currency, place == null ? null : _siteOf(place.kind, place.id, _dayOf(now())), minor);
    });
    return worth.partly;
  }
}

/// The month of [day] as the invoices name it.
String monthKeyOf(DateTime day) => '${day.year}-${day.month.toString().padLeft(2, '0')}';
