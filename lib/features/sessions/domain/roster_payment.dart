// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a place of a class owes and what paid it, as the roster answers it to whoever manages the billing or the services,
// and the port that settles an open place. For anybody else the roster carries none of it: such a place has no
// [PlacePayment] at all, which is not the same as a place that owes nothing.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What paid for a place.
enum PlacePaidKind {
  pass('session_pass'),
  trial('trial'),
  membership('membership'),
  invoice('invoice'),

  /// The person is paying for the place online at this moment.
  purchase('purchase'),

  /// Something this app does not know: the place is paid, and that is all it says.
  other('');

  const PlacePaidKind(this.wire);

  final String wire;

  static PlacePaidKind of(String? wire) => values.where((k) => k != other && k.wire == wire).firstOrNull ?? other;
}

/// What paid for one place: its kind, the classes left on a pass that counts them, the number of an invoice.
@immutable
class PlacePaidBy {
  const PlacePaidBy(this.kind, {this.left, this.number, this.credited = false});

  factory PlacePaidBy.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_place_paid_by');
    return PlacePaidBy(
      PlacePaidKind.of(r.stringOrNull('kind')),
      left: r.intOrNull('left'),
      number: r.stringOrNull('number'),
      credited: r.isTrue('credited'),
    );
  }

  final PlacePaidKind kind;
  final int? left;
  final String? number;

  /// The invoice was credited whole: the business decided that nothing is owed.
  final bool credited;
}

/// The payment facts of one place: [openMinor] is owed (null: nothing is), or [paidBy] says what paid; [passHeld] when
/// the person holds something that would pay an open place.
@immutable
class PlacePayment {
  const PlacePayment({required this.currency, this.openMinor, this.paidBy, this.passHeld = false});

  final String currency;
  final int? openMinor;
  final PlacePaidBy? paidBy;
  final bool passHeld;

  /// The facts of a roster's place, or null when the roster does not tell them to this reader.
  static PlacePayment? of(JsonReader place) {
    if (!place.json.containsKey('open_minor')) return null;
    final paid = place.raw('paid_by');
    return PlacePayment(
      openMinor: place.intOrNull('open_minor'),
      currency: place.stringOr('currency'),
      paidBy: paid == null ? null : PlacePaidBy.fromJson(paid),
      passHeld: place.isTrue('pass_held'),
    );
  }
}

/// How the desk settles an open place.
enum SettleHow {
  /// From what the person holds.
  pass('pass'),

  /// By an invoice of the class alone.
  invoice('invoice');

  const SettleHow(this.wire);

  final String wire;
}

/// Where an open place is settled: the server (`session_place_settle_v1`), or in memory beside the Demo's rosters.
abstract interface class PlaceSettlementPort {
  /// Settles [bookingId]; the same place asked again, under any request, answers what paid it the first time.
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  });
}
