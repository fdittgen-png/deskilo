// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two days of the Demo's in-memory sales orders, with the server's rules (1258): the day a line is wanted by is the
// order's own when it has one, else the line's; the ship day moves without a revision at the order's own version, the
// order's day replacing the lines' while it is set; a line's day before the order's date is refused; an order with
// goods left past their day is late. The rows keep the days (fake_customer_order_rows.dart); the order's view reads
// them through demoLineDates.
import 'demo_orders_domain.dart';
import 'fake_customer_order_rows.dart';

/// The key of the order's own ship day among the line identities, as the server's table writes it.
const demoOrderShipKey = '';

/// [lines] as a save stores them under the order's day [wanted]: each line takes it while it is set. A line's day
/// before [from], the order's date, is refused as the server refuses it (`line_<n>_requested_on`).
List<StandaloneLine> demoLinesDated(List<StandaloneLine> lines, DateTime? wanted, DateTime from) {
  final dated = [for (final l in lines) l.withRequestedOn(wanted ?? l.requestedOn)];
  final late = [
    for (final (i, l) in dated.indexed)
      if (l.requestedOn case final day? when day.isBefore(from)) 'line_${i + 1}_requested_on',
  ];
  if (late.isNotEmpty) throw OrderRefusal(OrderRefusalKind.incomplete, missing: late);
  return dated;
}

/// The days of each line of revision [r] of order [o] in the shape of the server's `line_dates`.
Map<String, Map<String, Object?>> demoLineDates(DemoOrderRow o, DemoOrderRevision r) {
  final head = o.shipDates[demoOrderShipKey];
  return {
    for (final l in r.lines)
      ?l.lineId: _lineDates(r.requestedOn ?? l.requestedOn, r.requestedOn != null ? 'order' : _source(l.requestedOn),
            head ?? o.shipDates[l.lineId], head != null ? 'order' : _source(o.shipDates[l.lineId])),
  };
}

String _source(DateTime? day) => day == null ? 'none' : 'line';

Map<String, Object?> _lineDates(DateTime? wanted, String wantedSource, DateTime? ships, String shipSource) => {
  'requested_on': _day(wanted),
  'requested_source': wantedSource,
  'ship_confirmed_on': _day(ships),
  'ship_source': shipSource,
  'late_vs_requested': wanted != null && ships != null && ships.isAfter(wanted),
};

String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

/// Whether [o] is late on [today], as the server reads it: goods left to deliver ([delivered] false) on a goods line
/// of the revision in force whose ship day, else its day wanted, is before [today].
bool demoOrderLate(DemoOrderRow o, {required DateTime today, required bool delivered}) {
  if (delivered || o.kind.type == OrderType.returnOrder) return false;
  if (o.status != OrderStatus.confirmed && o.status != OrderStatus.invoiced) return false;
  final inForce = o.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
  if (inForce == null) return false;
  final dates = demoLineDates(o, inForce);
  return inForce.lines.any((l) {
    if (l.supply != 'goods') return false;
    final d = dates[l.lineId];
    final day = DateTime.tryParse('${d?['ship_confirmed_on'] ?? d?['requested_on'] ?? ''}');
    return day != null && day.isBefore(today);
  });
}

/// Sets the ship days of [o] at [expectedVersion], as set_order_ship_dates_v1 does: refused on a cancelled order, at a
/// stale version, for a day before the order's date or a line the order does not have. Answers the new version.
int demoSetShipDates(DemoOrderRow o, {required int expectedVersion, required OrderShipDatesInput input}) {
  if (o.status == OrderStatus.cancelled) throw const OrderRefusal(OrderRefusalKind.state);
  if (o.shipVersion != expectedVersion) throw const OrderRefusal(OrderRefusalKind.stale);
  // the lines a day may name: the draft's and those of the revision in force
  final known = {
    for (final r in o.revisions)
      if (!r.confirmed || !r.superseded) ...[for (final l in r.lines) ?l.lineId],
  };
  final bad = _shipDaysRefused(input, known, o.revisions.last.orderedOn);
  if (bad.isNotEmpty) throw OrderRefusal(OrderRefusalKind.incomplete, missing: bad);
  _writeShipDays(o, input, known);
  return ++o.shipVersion;
}

/// What the server refuses in [input]: a day before [from], the order's date, or a line not among [known].
List<String> _shipDaysRefused(OrderShipDatesInput input, Set<String> known, DateTime from) => [
  if (input.orderDay case final day? when day.isBefore(from)) 'ship_confirmed_on',
  for (final (i, e) in input.lines.entries.indexed)
    if (!known.contains(e.key))
      'line_${i + 1}_line_id'
    else if (e.value case final day? when day.isBefore(from))
      'line_${i + 1}_ship_confirmed_on',
];

/// Writes [input] into [o]'s ship days: the order's day on every line of [known], else each line sent set or cleared.
void _writeShipDays(DemoOrderRow o, OrderShipDatesInput input, Set<String> known) {
  if (input.orderDay case final day?) {
    for (final id in [demoOrderShipKey, ...known]) {
      o.shipDates[id] = day;
    }
    return;
  }
  o.shipDates.remove(demoOrderShipKey);
  for (final MapEntry(key: id, value: day) in input.lines.entries) {
    if (day == null) {
      o.shipDates.remove(id);
    } else {
      o.shipDates[id] = day;
    }
  }
}

/// After [o]'s revision [confirmed] is confirmed: the ship days of lines it no longer has are gone.
void demoDropRemovedShipDates(DemoOrderRow o, DemoOrderRevision confirmed) {
  final kept = {for (final l in confirmed.lines) ?l.lineId};
  o.shipDates.removeWhere((id, _) => id != demoOrderShipKey && !kept.contains(id));
}
