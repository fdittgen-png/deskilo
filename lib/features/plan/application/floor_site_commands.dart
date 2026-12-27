// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/floor_plan_repository.dart';

/// Moves the floors of a business between its sites.
class FloorSiteCommands {
  /// Writes through the plan of the business.
  const FloorSiteCommands(this._plan);

  final FloorPlanRepository _plan;

  /// Puts the floor [levelId] to [siteId] from the day [from] on; null is the default site.
  Future<void> move(String levelId, String? siteId, {required DateTime from}) =>
      _plan.setLevelSite(levelId, siteId, from: from);
}

/// Why the server refuses the day of a move: the books are closed until openFrom, or, without one, the day is ahead.
/// Null when [error] says nothing of a day.
({DateTime? openFrom})? floorDayRefusal(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return null;
  try {
    return switch (jsonDecode(details)) {
      {'field': 'day', 'reason': 'ahead'} => (openFrom: null),
      {'field': 'day', 'reason': 'closed', 'open_from': final String open} => (openFrom: DateTime.parse(open)),
      _ => null,
    };
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'plan', 'a refusal without a detail to read', error: e, stackTrace: st);
    return null;
  }
}
