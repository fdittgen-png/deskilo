// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business cancels a person's booking (1237): whoever cancels decides. The server knows the side from the caller
// (staff who manage the bookings or the services, cancelling another person's booking), never from the app; a
// cancellation by the business is never late, so a paid deposit is returned in full. Where the deposit is arrhes (the
// country's catalogue says so: France), the business also owes the person as much again: the sheet offers that
// compensation, prefilled with the deposit and editable down to nothing. These are the facts the sheet reads and
// sends, and the port the app and the Demo answer them through.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What the business's cancel sheet offers for one booking (`session_business_cancel_offer_v1`). The amounts are said
/// only to whoever issues invoices: [depositMinor] and [currency] are null otherwise.
@immutable
class BusinessCancelOffer {
  const BusinessCancelOffer({
    required this.bookingId,
    required this.arrhes,
    required this.compensationMinor,
    this.depositState,
    this.depositMinor,
    this.currency,
  });

  /// Reads the server's answer; a key it does not send reads as nothing offered.
  factory BusinessCancelOffer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_business_cancel_offer_v1');
    return BusinessCancelOffer(
      bookingId: r.string('booking_id'),
      arrhes: r.boolOr('arrhes', fallback: false),
      compensationMinor: r.intOrNull('compensation_minor') ?? 0,
      depositState: r.stringOrNull('deposit_state'),
      depositMinor: r.intOrNull('deposit_minor'),
      currency: r.stringOrNull('currency'),
    );
  }

  final String bookingId;

  /// The deposit is arrhes where the business is: the business that cancels owes as much again.
  final bool arrhes;

  /// The compensation the sheet prefills: the deposit where it is paid arrhes and the caller issues invoices, else 0.
  final int compensationMinor;

  /// 'held', 'paid' or 'lapsed'; null when the booking asked no deposit.
  final String? depositState;
  final int? depositMinor;
  final String? currency;

  /// Whether the sheet shows the compensation line: something is owed and its amount and currency are known.
  bool get offersCompensation => compensationMinor > 0 && depositMinor != null && currency != null;

  /// Whether a deposit was paid, so the sheet says it is returned in full.
  bool get returnsPaidDeposit => depositState == 'paid';
}

/// Why a compensation typed on the sheet cannot be sent: none ([compensationValid]) is sendable.
enum CompensationProblem {
  /// Not an amount, or below nothing.
  invalid,

  /// More than the arrhes: the law asks as much again, not more, and the server refuses it.
  overDeposit,
}

/// Checks [minor], the compensation typed, against the [depositMinor] it may not exceed; null when it may be sent (0
/// included: the business and the person may agree on less, down to nothing).
CompensationProblem? compensationProblem(int? minor, int depositMinor) => switch (minor) {
  null => CompensationProblem.invalid,
  < 0 => CompensationProblem.invalid,
  final m when m > depositMinor => CompensationProblem.overDeposit,
  _ => null,
};

/// The answer of a cancellation by the business: the booking, whether it was late (never, for the business), the side
/// the server recorded, and the compensation credit note when one was issued.
@immutable
class BusinessCancelAnswer {
  const BusinessCancelAnswer({required this.bookingId, required this.late, this.side, this.compensationInvoiceId});

  /// Reads `session_cancel_for_business_v1`'s answer.
  factory BusinessCancelAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_cancel_for_business_v1');
    return BusinessCancelAnswer(
      bookingId: r.string('booking_id'),
      late: r.boolOr('late', fallback: false),
      side: r.stringOrNull('side'),
      compensationInvoiceId: r.stringOrNull('compensation_invoice_id'),
    );
  }

  final String bookingId;
  final bool late;

  /// 'business' or 'person', as the server decided from the caller.
  final String? side;
  final String? compensationInvoiceId;
}

/// Where the business's cancel sheet reads its offer and cancels: the server, or the Demo's rosters.
abstract interface class BusinessCancelPort {
  /// What the sheet offers for [bookingId]; refused (DKO09) for a booking the caller does not cancel as the business.
  Future<BusinessCancelOffer> offer(String workspaceId, {required String bookingId});

  /// Cancels [bookingId] as the business under [requestId] and, when [compensationMinor] is above 0, issues the
  /// compensation on arrhes; one transaction, so a refused compensation cancels nothing.
  Future<BusinessCancelAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required int compensationMinor,
  });
}
