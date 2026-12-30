// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit of an accepted quote: a share of it or an amount, asked with an invoice of its own that the final invoice
// takes off once it is paid. The server splits, prices and checks it; nothing here computes an amount.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import 'order_collective.dart';
import 'quote_conversion.dart';
import 'standalone_missing.dart';

/// Whether the deposit invoice was paid, as the server reads it from confirmed money.
enum QuoteDepositState {
  unpaid('unpaid'),

  /// A part came in; [QuoteDeposit.dueCents] is what is left.
  partly('partly'),

  /// Payments that nobody has decided yet cover the rest.
  awaitingApproval('awaiting_approval'),
  paid('paid'),

  /// A part came in and [QuoteDeposit.givenUpCents], the rest, was given up.
  givenUp('given_up'),

  /// A word of a newer server: the page then says nothing about the payment.
  unknown('');

  const QuoteDepositState(this.wire);

  /// The word the server sends.
  final String wire;

  /// [raw] as this app reads it; a word it does not know is [unknown].
  static QuoteDepositState of(String raw) =>
      values.firstWhere((s) => s != unknown && s.wire == raw, orElse: () => unknown);
}

/// The deposit that stands on a quote, as the quote and its order say it.
@immutable
class QuoteDeposit {
  const QuoteDeposit({
    required this.invoiceId,
    required this.number,
    required this.amountCents,
    required this.netCents,
    required this.vatCents,
    required this.currency,
    required this.dueCents,
    required this.state,
    this.percent,
    this.creditedCents = 0,
    this.givenUpCents = 0,
    this.askedOn,
    this.dueOn,
    this.paidOn,
    this.collective,
  });

  factory QuoteDeposit.fromJson(JsonReader r) => QuoteDeposit(
    invoiceId: r.string('invoice_id'),
    number: r.stringOr('number'),
    percent: r.numOrNull('percent'),
    amountCents: r.integer('amount_minor'),
    netCents: r.integer('net_minor'),
    vatCents: r.integer('vat_minor'),
    currency: r.stringOr('currency'),
    creditedCents: r.intOrNull('credited_minor') ?? 0,
    givenUpCents: r.intOrNull('given_up_minor') ?? 0,
    dueCents: r.integer('due_minor'),
    state: QuoteDepositState.of(r.stringOr('state')),
    askedOn: r.dateTimeOrNull('asked_on'),
    dueOn: r.dateTimeOrNull('due_on'),
    paidOn: r.dateTimeOrNull('paid_on'),
    collective: OrderCollective.maybeFromJson(r.objectOrNull('collective')),
  );

  /// The deposit [r] says, null without one: a server of the last release does not send the key.
  static QuoteDeposit? maybeFromJson(JsonReader? r) => r == null ? null : QuoteDeposit.fromJson(r);

  final String invoiceId;
  final String number;

  /// The share that was asked; null when an amount was asked.
  final num? percent;

  /// What was asked, VAT included.
  final int amountCents;
  final int netCents;
  final int vatCents;
  final String currency;

  /// What credit notes gave back of it so far.
  final int creditedCents;

  /// What of it was given up: neither paid nor asked for any more.
  final int givenUpCents;

  /// What confirmed money still leaves open; the whole amount while a part payment of its [collective] invoice is not divided.
  final int dueCents;
  final QuoteDepositState state;
  final DateTime? askedOn;
  final DateTime? dueOn;

  /// The day of the last confirmed payment; null until it is paid.
  final DateTime? paidOn;

  /// The collective invoice it was taken into, where its money is recorded; null while it stands alone.
  final OrderCollective? collective;

  /// Whether what is left of this deposit alone is known: a part payment of a collective invoice is nobody's in particular.
  bool get amountsKnown => collective?.divided ?? true;
}

/// Why the deposit that stands on a quote holds up the invoice of the rest.
enum DepositHold {
  /// Confirmed money does not cover the deposit invoice.
  unpaid,

  /// The deposit is higher than what is left to invoice.
  exceeds;

  /// The hold among the facts the server named as [missing]; null when the deposit is not what stands in the way.
  static DepositHold? of(Iterable<String> missing) {
    for (final key in missing) {
      final hold = _of(key);
      if (hold != null) return hold;
    }
    return null;
  }

  /// Whether the deposit is all that stands in the way, so that its own words say everything.
  static bool isAllOf(Iterable<String> missing) => missing.isNotEmpty && missing.every((key) => _of(key) != null);

  static DepositHold? _of(String key) => switch (StandaloneDraftFact.fromWire(key)) {
    StandaloneDraftFact.depositUnpaid => unpaid,
    StandaloneDraftFact.depositExceeds => exceeds,
    _ => null,
  };
}

/// How much is asked: a share of the total, or an amount.
@immutable
sealed class DepositAsk {
  const DepositAsk();
}

/// [percent] of the total in force, above 0 and below 100.
final class DepositShare extends DepositAsk {
  const DepositShare(this.percent);

  final num percent;
}

/// [cents] in the business's currency, VAT included.
final class DepositAmount extends DepositAsk {
  const DepositAmount(this.cents);

  final int cents;
}

/// Why a deposit may not be asked; every other refusal is the quote's own.
enum QuoteDepositRefusalKind {
  /// DKQ18: no deposit invoice on a quote is known in the country of the business.
  country,

  /// DKQ18 with the reason `received_only`: the country has a deposit invoice for money received on an order, and none before it.
  receivedOnly,

  /// DKQ06: the share is not above 0 and below 100.
  share,

  /// DKQ06: the amount is not above zero and below the total ([QuoteDepositRefusal.belowCents]).
  amount,
}

/// A refusal that only a deposit has.
class QuoteDepositRefusal implements TypedRefusal {
  const QuoteDepositRefusal(this.kind, {this.belowCents});

  final QuoteDepositRefusalKind kind;

  /// The total the amount has to stay below, when the server named it.
  final int? belowCents;

  @override
  String toString() => 'QuoteDepositRefusal($kind, $belowCents)';
}

/// The server's two deposit commands.
abstract interface class QuoteDepositPort {
  /// The deposit invoice [ask] makes on the accepted quote, as the real issuer previews it; nothing is issued.
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  });

  /// Issues the prepared deposit under [requestId]; the same request answers the same invoice.
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  });
}
