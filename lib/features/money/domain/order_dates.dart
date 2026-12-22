// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two days of an order and of each of its lines, as the server reads them (migration 1258): the day the customer
// wants the goods by, which is part of what was ordered and frozen with the revision, and the day the seller promises
// to ship them, which moves without a new revision at the order's own version. The order's day replaces its lines'
// days; the server applies that rule and says where each day comes from. Nothing here decides a day.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// Where one of a line's days comes from: the order's own day, the line's own, or none at all.
enum OrderDateSource {
  order,
  line,
  none;

  /// The source the server named; none for a word this app does not know.
  static OrderDateSource of(String? wire) => switch (wire) {
    'order' => order,
    'line' => line,
    _ => none,
  };
}

DateTime? _day(String? text) => text == null ? null : DateTime.tryParse(text);

/// The two days of one order line, as one entry of a revision's `line_dates`.
@immutable
class OrderLineDates {
  const OrderLineDates({
    this.requestedOn,
    this.requestedSource = OrderDateSource.none,
    this.shipOn,
    this.shipSource = OrderDateSource.none,
    this.lateVsRequested = false,
  });

  /// Reads one entry of `line_dates`.
  factory OrderLineDates.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'order line dates');
    return OrderLineDates(
      requestedOn: _day(r.stringOrNull('requested_on')),
      requestedSource: OrderDateSource.of(r.stringOrNull('requested_source')),
      shipOn: _day(r.stringOrNull('ship_confirmed_on')),
      shipSource: OrderDateSource.of(r.stringOrNull('ship_source')),
      lateVsRequested: r.isTrue('late_vs_requested'),
    );
  }

  /// The day the customer wants the line by; null: none.
  final DateTime? requestedOn;
  final OrderDateSource requestedSource;

  /// The day the seller promised to ship the line; null: none yet.
  final DateTime? shipOn;
  final OrderDateSource shipSource;

  /// The promised ship day falls after the day wanted (the server compares them; it refuses neither).
  final bool lateVsRequested;
}

/// The days of a revision's lines by line identity, as `line_dates` gives them; empty from a server before them.
Map<String, OrderLineDates> lineDatesOf(JsonReader r) => switch (r.raw('line_dates')) {
  final Map<String, Object?> m => {for (final e in m.entries) e.key: OrderLineDates.fromJson(e.value)},
  _ => const {},
};

/// The order's own ship day, the version a change of the ship days names, and whether the order is late.
@immutable
class OrderShipDates {
  const OrderShipDates({this.shipOn, this.version = 0, this.late = false});

  /// Reads the order-level keys of an order's JSON; a server before the ship days answers none of them.
  factory OrderShipDates.fromJson(JsonReader r) => OrderShipDates(
    shipOn: _day(r.stringOrNull('ship_confirmed_on')),
    version: r.intOrNull('ship_dates_version') ?? 0,
    late: r.isTrue('late'),
  );

  /// No ship day, at the first version, not late: what a server before the ship days says.
  static const none = OrderShipDates();

  /// The day the seller promised to ship the whole order; null: none (the lines may have their own).
  final DateTime? shipOn;

  /// The version a change of the ship days names; the server refuses a stale one.
  final int version;

  /// Goods are left to deliver past their day (the ship day promised, else the day wanted), as the server reads it.
  final bool late;
}

/// The ship days the seller sets: the order's own [orderDay] and the lines' [lines] by line identity (a null day
/// clears that line's). While [orderDay] is set every line takes it and [lines] are not read.
@immutable
class OrderShipDatesInput {
  const OrderShipDatesInput({this.orderDay, this.lines = const {}});

  final DateTime? orderDay;
  final Map<String, DateTime?> lines;

  /// The lines as the command takes them.
  List<Map<String, Object?>> linesWire() => [
    for (final e in lines.entries)
      {
        'line_id': e.key,
        'date': switch (e.value) {
          final day? => isoDay(day),
          null => null,
        },
      },
  ];
}

/// The ship days of an order, written without a new revision.
abstract interface class OrderShipDatesWriter {
  /// Sets the ship days of [orderId] at their [expectedVersion]; answers the new version.
  Future<int> setShipDates(
    String workspaceId,
    String orderId, {
    required int expectedVersion,
    required OrderShipDatesInput input,
  });
}
