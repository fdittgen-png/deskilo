// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- a refused booking command, as the server raises it (1078): the code and the reason its detail
// names. Pure: the detail may be a JSON text, a map, or anything else, and an unknown code or reason is named, never
// thrown.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import 'session_booking_refusal.dart';

/// What a refused booking command was refused for.
enum SessionRefusalKind {
  /// DKO08: the booking, the reason naming why.
  booking(DkCode.dko08),

  /// DKO09: no such booking for this person.
  cancel(DkCode.dko09),

  /// DKO10: the request id was sent before for something else.
  requestReused(DkCode.dko10),

  /// DKN01: the sessions are off in this business.
  off(DkCode.dkn01),

  /// Any other code: not a refusal of a booking.
  other('');

  const SessionRefusalKind(this.code);

  final String code;
}

/// A refusal of a booking command.
class SessionRefusal {
  const SessionRefusal(this.kind, this.reason);

  /// The refusal [code] and [details] name. [details] as the server sent it: `{"reason": "full"}` as text or a map.
  factory SessionRefusal.of(String? code, Object? details) => SessionRefusal(
    SessionRefusalKind.values.where((k) => k != SessionRefusalKind.other && k.code == code).firstOrNull ??
        SessionRefusalKind.other,
    SessionBookingRefusal.of(_reason(details)),
  );

  final SessionRefusalKind kind;

  /// The reason of a [SessionRefusalKind.booking]; [SessionBookingRefusal.other] when none this app knows is named.
  final SessionBookingRefusal reason;

  /// The session is full, and the person may still be offered the waiting list.
  bool get full => kind == SessionRefusalKind.booking && reason == SessionBookingRefusal.full;

  /// The reason a detail names: a map's `reason`, or the same in JSON text; anything else names none.
  static String? _reason(Object? details) => switch (details) {
    final Map<Object?, Object?> map => JsonReader.of(map, context: 'session_refusal').textOrAbsent(_reasonKey),
    final String text => _reasonInText.firstMatch(text)?.group(1),
    _ => null,
  };

  static const _reasonKey = 'reason';
  static final _reasonInText = RegExp(r'"reason"\s*:\s*"(\w+)"');
}
