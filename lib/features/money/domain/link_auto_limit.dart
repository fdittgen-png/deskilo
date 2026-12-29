// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Up to where a change of a linked order is taken over by itself, measured against the order as it was first sent.
/// Without a percent and without an amount every change of a line or a price asks.
class LinkAutoLimit {
  /// Up to [percentTenths] tenths of a percent and up to [cents] of the order's currency; null gives no such limit.
  const LinkAutoLimit({this.percentTenths, this.cents});

  /// Reads the limit under the names [percent] and [cents]; none on a server that does not know it.
  factory LinkAutoLimit.of(JsonReader r, {String percent = 'percent', String cents = 'cents'}) => LinkAutoLimit(
    percentTenths: switch (r.raw(percent)) {
      final num said => (said * 10).round(),
      _ => null,
    },
    cents: r.intOrNull(cents),
  );

  final int? percentTenths;
  final int? cents;

  /// The percent as the server takes it.
  num? get percent => percentTenths == null ? null : percentTenths! / 10;

  /// Whether every change asks.
  bool get isEmpty => percentTenths == null && cents == null;

  /// The tenths of a percent typed as [value], or null where it is none: between 0 and 100 with at most one decimal.
  static int? tenthsOf(num? value) {
    if (value == null || value < 0 || value > 100) return null;
    final tenths = (value * 10).round();
    return (tenths / 10 - value).abs() < 1e-9 ? tenths : null;
  }
}

/// Why a change asks a person although taking over by itself is on.
enum LimitReason {
  noLimit('no_limit'),
  currency('currency'),
  lineNew('line_new'),
  lineGone('line_gone'),
  thing('thing'),
  total('total'),
  price('price'),
  quantity('quantity'),

  /// Something no limit measures, also a reason of a newer server.
  unknown('unknown');

  const LimitReason(this.wire);

  /// Its name on the server.
  final String wire;

  /// The reason called [wire].
  static LimitReason of(String wire) => values.where((v) => v.wire == wire).firstOrNull ?? unknown;
}

/// The limit one change was weighed by and, where a person is asked, why. Only the side that answers reads it.
class WeighedChange {
  const WeighedChange({required this.limit, this.asks, this.line = '', this.was = 0, this.now = 0, this.overAmount = false});

  /// Reads the limits of a change; null where none was looked at, also on a server that does not know them.
  static WeighedChange? of(JsonReader? r) {
    if (r == null) return null;
    final asks = r.stringOrNull('asks');
    return WeighedChange(
      limit: LinkAutoLimit.of(r),
      asks: asks == null ? null : LimitReason.of(asks),
      line: r.stringOr('line'),
      was: _number(r.raw('was')),
      now: _number(r.raw('now')),
      overAmount: r.stringOr('over') == 'cents',
    );
  }

  static num _number(Object? said) => said is num ? said : 0;

  final LinkAutoLimit limit;

  /// Null when the change was within the limit.
  final LimitReason? asks;

  /// The line it is about; empty when it is about the whole order.
  final String line;

  /// What is measured before and after: cents of a total or a price, or a quantity.
  final num was;
  final num now;

  /// Whether the amount is what it passes, and not the percent.
  final bool overAmount;
}
