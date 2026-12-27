// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads from a failed save which place of a lease was refused, and why.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/lease_places.dart';

/// The refused place in [error], or null when [error] says nothing of a place.
LeasePlaceRefusal? leasePlaceRefused(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return null;
  try {
    return leasePlaceRefusal(jsonDecode(details));
  } on FormatException catch (e, st) {
    // a detail that is not our JSON is no hint: the caller shows the general words
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'a refusal without a detail to read', error: e, stackTrace: st);
    return null;
  }
}
