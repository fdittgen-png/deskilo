// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads from a failed save which place of a lease was refused, and why.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/lease_places.dart';

/// The refused place in [error], or null when [error] says nothing of a place.
LeasePlaceRefusal? leasePlaceRefused(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return null;
  try {
    return leasePlaceRefusal(jsonDecode(details));
  } on FormatException {
    // trace-exempt: a detail that is not our JSON is no hint; the caller traces the refusal and shows the general words
    return null;
  }
}
