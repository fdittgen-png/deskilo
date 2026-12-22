// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place on a floor the business rents itself is booked and rented out only as its own lease allows. The server refuses
// the rest with one code and says which rule refused in the refusal's details; this reads them.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';

/// The rule of a rented floor that refused a booking, by its name in the refusal's details.
enum RentedFloorRule {
  /// A rented floor is used room by room, never as a whole.
  wholeLevel('whole_level'),

  /// The room has no active lease.
  notLeased('not_leased'),

  /// The booking starts before the lease does.
  notYetAvailable('not_yet_available'),

  /// The booking ends after the lease does.
  noLongerAvailable('no_longer_available'),

  /// The room is not open to the person or customer the booking is for.
  notOpenToCustomer('not_open_to_customer');

  const RentedFloorRule(this.wire);

  final String wire;
}

/// What a rented floor's refusal says: the rule, null for one this version does not know, and the first or last day of the
/// lease (`2027-04-10`) where the rule has one.
typedef RentedFloorRefusal = ({RentedFloorRule? rule, String? day});

/// [refusal] read as a rented floor's, or null when it is another refusal.
RentedFloorRefusal? rentedFloorRefusalOf(Refusal refusal) {
  if (refusal.code != DkCode.dkk48) return null;
  final Object? details;
  try {
    details = jsonDecode(refusal.details ?? '{}');
  } on FormatException catch (e, st) {
    // still a rented floor's refusal, as its code says: only its rule is not known, and the words are general
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'a rented floor refusal detail was not read',
      error: e,
      stackTrace: st,
    );
    return (rule: null, day: null);
  }
  if (details is! Map<String, Object?>) return (rule: null, day: null);
  final reason = details['reason'];
  final day = details['date'];
  return (rule: RentedFloorRule.values.where((r) => r.wire == reason).firstOrNull, day: day is String ? day : null);
}
