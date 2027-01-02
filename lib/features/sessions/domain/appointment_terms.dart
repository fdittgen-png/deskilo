// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an appointment costs before it is booked, and what cancelling one does to the money. The server decides both by the
// rules the booking and the cancellation follow; nothing here computes a deposit or guesses a rule.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The price of a service booked as an appointment, its deposit and until when that would be due (`appointment_terms_v1`).
@immutable
class AppointmentTerms {
  const AppointmentTerms({
    required this.priceMinor,
    required this.currency,
    this.depositMinor = 0,
    this.holdUntil,
    this.arrhes = false,
  });

  /// Reads the server's answer; one without its price or its currency throws, so it is never read as free.
  factory AppointmentTerms.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'appointment_terms_v1');
    return AppointmentTerms(
      priceMinor: r.integer('price_minor'),
      currency: r.string('currency'),
      depositMinor: r.intOrNull('deposit_minor') ?? 0,
      holdUntil: r.dateTimeOrNull('hold_until'),
      arrhes: r.isTrue('arrhes'),
    );
  }

  /// The price in minor units of [currency]; 0 when the business gave none.
  final int priceMinor;
  final String currency;

  /// The deposit asked with the booking; 0 when none is.
  final int depositMinor;

  /// Until when the deposit would have to be paid if the appointment were booked now.
  final DateTime? holdUntil;

  /// Whether the country's invoice calls the deposit arrhes.
  final bool arrhes;
}

/// What cancelling a booking now does to the money (`session_cancel_terms_v1`).
@immutable
class CancelTerms {
  const CancelTerms({
    this.late = false,
    this.currency = '',
    this.depositMinor,
    this.depositKept = false,
    this.arrhes = false,
    this.chargedMinor,
  });

  /// Reads the server's answer.
  factory CancelTerms.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_cancel_terms_v1');
    return CancelTerms(
      late: r.isTrue('late'),
      currency: r.stringOr('currency'),
      depositMinor: r.intOrNull('deposit_minor'),
      depositKept: r.isTrue('deposit_kept'),
      arrhes: r.isTrue('arrhes'),
      chargedMinor: r.intOrNull('charged_minor'),
    );
  }

  /// Whether the free cancellation is over.
  final bool late;
  final String currency;

  /// The deposit the person paid; null when there is none.
  final int? depositMinor;

  /// Whether the business keeps that deposit.
  final bool depositKept;
  final bool arrhes;

  /// The price the business may charge for the late cancellation; null when it charges none.
  final int? chargedMinor;
}

/// Where the terms of an appointment are read.
abstract interface class AppointmentTermsPort {
  /// What service [serviceId] of [workspaceId] costs if it is booked now.
  Future<AppointmentTerms> terms(String workspaceId, {required String serviceId});
}

/// Where what a cancellation does to the money is read.
abstract interface class CancelTermsPort {
  /// What cancelling [bookingId] of [workspaceId] now does.
  Future<CancelTerms> cancelTerms(String workspaceId, {required String bookingId});
}
