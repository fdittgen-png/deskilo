// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../features/reservations/domain/reservation_refusal.dart';
import '../../codes/dk_code.dart';

/// #4156 — a Demo booking refusal, shaped as the real data boundary raises it:
/// the typed refusal a person's screen reads, from the code (and the words,
/// where the server has no code of its own) the real server answers with.
/// [cause] is the server's answer itself, where a screen reads more of it.
ReservationRefused demoBookingRefusal({
  required String message,
  String? code,
  Object? details,
  Object? cause,
}) => ReservationRefused(
  ReservationRefusal.fromServer(code: code, message: message, details: details),
  cause: cause,
);

/// #4841 — `enforce_one_place`'s refusal: the member already holds [allowance]
/// bookings in that period, the limit it names, in its words and its DETAIL.
ReservationRefused demoOnePlaceRefusal(int allowance) => demoBookingRefusal(
  message:
      'you already have a reservation in that period '
      '(at most $allowance at a time)',
  code: DkCode.dkk19,
  details: {'limit': allowance},
);
