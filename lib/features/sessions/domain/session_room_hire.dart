// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a practitioner pays for a room reserved for their own work: the price a reservation would cost, asked before it is
// made; the price kept with one that was made, with what cancelling it now would cost; what is charged for it; and the
// customer a practitioner is invoiced as. Every figure is the server's answer. Where it says that a price applies without
// saying which, the app says the same and works nothing out.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../money/domain/space_rental.dart' show PriceLineMode, PriceUnit;
import '../../money/domain/standalone_invoice.dart' show StandaloneIssued;

/// The terms a room is hired at: what is counted, what one of them costs, the amount, and until when cancelling is free.
@immutable
class RoomHireTerms {
  const RoomHireTerms({
    required this.unit,
    required this.mode,
    required this.units,
    required this.unitPriceMinor,
    required this.amountMinor,
    required this.currency,
    required this.cancelUntil,
    required this.lateSharePercent,
  });

  /// The terms in [r]: a priced answer of the quote, or one of the prices kept with a reservation.
  factory RoomHireTerms.read(JsonReader r) => RoomHireTerms(
    unit: PriceUnit.of(r.stringOrNull('unit')),
    mode: PriceLineMode.of(r.stringOrNull('mode')),
    units: r.integer('units'),
    unitPriceMinor: r.integer('unit_price_minor'),
    amountMinor: r.integer('amount_minor'),
    currency: r.string('currency'),
    cancelUntil: r.dateTime('cancel_until'),
    lateSharePercent: r.integer('late_share_percent'),
  );

  /// Null for a unit this app does not know: the amount is then said without how it came about.
  final PriceUnit? unit;
  final PriceLineMode mode;
  final int units, unitPriceMinor, amountMinor;
  final String currency;

  /// The last moment its practitioner cancels for nothing; the start itself when cancelling stays free until then.
  final DateTime cancelUntil;

  /// The share of the amount owed after that, in percent.
  final int lateSharePercent;

  /// Whether [other] costs the same under the same conditions.
  bool sameAs(RoomHireTerms other) =>
      amountMinor == other.amountMinor &&
      currency == other.currency &&
      cancelUntil.isAtSameMomentAs(other.cancelUntil) &&
      lateSharePercent == other.lateSharePercent;
}

/// What a reservation would cost.
sealed class RoomHireQuote {
  const RoomHireQuote();

  /// The answer of `session_room_hire_quote_v1`.
  factory RoomHireQuote.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_room_hire_quote_v1');
    if (!r.boolOr('charged', fallback: false)) return const RoomHireNothing();
    if (r.boolOr('hidden', fallback: false)) return const RoomHireHidden();
    return RoomHirePriced(RoomHireTerms.read(r));
  }

  /// Whether [other] says the same price: what was shown is then still what is charged.
  bool sameAs(RoomHireQuote other) => switch ((this, other)) {
    (RoomHirePriced(:final terms), RoomHirePriced(terms: final now)) => terms.sameAs(now),
    _ => runtimeType == other.runtimeType,
  };
}

/// The reservation costs nothing.
final class RoomHireNothing extends RoomHireQuote {
  const RoomHireNothing();
}

/// It costs something, and its price is for the practitioner and for finance to read.
final class RoomHireHidden extends RoomHireQuote {
  const RoomHireHidden();
}

/// It costs [terms].
final class RoomHirePriced extends RoomHireQuote {
  const RoomHirePriced(this.terms);

  final RoomHireTerms terms;
}

/// What a hire's invoice lacks, of the facts the hire itself settles; [unknown] is anything else, worded from the
/// server's own facts.
enum RoomHireLack {
  customer('unknown_subject'),
  currency('currency'),
  service('no_hire_service'),
  unknown(null);

  const RoomHireLack(this.wire);

  /// The server's name of it.
  final String? wire;

  /// What the server's [facts] name.
  static RoomHireLack of(String facts) =>
      values.firstWhere((lack) => lack.wire == facts, orElse: () => unknown);
}

/// What is charged for a reservation: its hire, or the share of it a late cancellation costs.
@immutable
class RoomHireCharge {
  const RoomHireCharge({
    required this.late,
    required this.amountMinor,
    required this.currency,
    this.invoiceId,
    this.invoiceNumber,
    this.heldReason,
  });

  final bool late;
  final int amountMinor;
  final String currency;

  /// The invoice it is on, and its number; null while it is on none.
  final String? invoiceId, invoiceNumber;

  /// What its invoice lacks, in the server's words (facts, comma-separated); null while nothing is known to be missing.
  final String? heldReason;

  /// Whether its invoice lacks something the business has to put right.
  bool get held => heldReason != null;
}

/// The prices kept with one reservation, and what became of them.
@immutable
class RoomHireRecord {
  const RoomHireRecord({this.terms, this.earlier = const [], this.charge, this.cancelNowMinor});

  /// The answer of `session_room_hire_v1`: the price in force comes first, the ones a move replaced after it.
  factory RoomHireRecord.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_room_hire_v1');
    RoomHireTerms? inForce;
    final earlier = <RoomHireTerms>[];
    for (final raw in r.listOrAbsent('prices')) {
      final price = JsonReader.of(raw, context: 'session_room_hire_v1.prices');
      final terms = RoomHireTerms.read(price);
      price.dateTimeOrNull('superseded_at') == null ? inForce = terms : earlier.add(terms);
    }
    return RoomHireRecord(
      terms: inForce,
      earlier: earlier,
      charge: switch (r.objectOrNull('charge')) {
        final c? => RoomHireCharge(
          late: c.stringOrNull('kind') == 'late_cancellation',
          amountMinor: c.integer('amount_minor'),
          currency: c.string('currency'),
          invoiceId: c.stringOrNull('invoice_id'),
          invoiceNumber: c.stringOrNull('invoice_number'),
          heldReason: c.stringOrNull('held_reason'),
        ),
        null => null,
      },
      cancelNowMinor: r.intOrNull('cancel_now_minor'),
    );
  }

  /// The price in force; null for a reservation that costs nothing.
  final RoomHireTerms? terms;

  /// The prices it had before it was moved, the latest first.
  final List<RoomHireTerms> earlier;

  /// Null while nothing is charged for it.
  final RoomHireCharge? charge;

  /// What its reader would owe for cancelling it now; null when there is nothing left to cancel.
  final int? cancelNowMinor;
}

/// The question what a reservation would cost: of a room from one time to another for a practitioner (null: the caller
/// themselves), or of the reservation [reservationId] moved there.
typedef RoomHireAsk = ({
  String workspaceId,
  String roomId,
  DateTime from,
  DateTime to,
  String? practitionerId,
  String? reservationId,
});

/// Where the prices of the rooms hired are read, and the customer a practitioner is invoiced as is set. A refusal is the
/// server's (DKO17 with its reason, DKN01).
abstract interface class SessionRoomHirePort {
  /// What the reservation [ask] speaks of would cost; refused when it could not be made for want of a price or a customer.
  Future<RoomHireQuote> quote(RoomHireAsk ask);

  /// The prices kept with [reservationId], for its practitioner and for finance.
  Future<RoomHireRecord> record(String workspaceId, String reservationId);

  /// The customer each practitioner of the business is invoiced as: member ids by practitioner id.
  Future<Map<String, String>> customers(String workspaceId);

  /// Invoices [practitionerId]'s hire to the customer [memberId]; null links them to nobody.
  Future<void> linkCustomer(String workspaceId, String practitionerId, String? memberId);

  /// Invoices what [reservationId] owes, once per [requestId]; one that is on an invoice already answers that invoice.
  /// Refused with what the invoice lacks (DKI01, the facts in its details).
  Future<StandaloneIssued> invoice(String workspaceId, {required String reservationId, required String requestId});
}
