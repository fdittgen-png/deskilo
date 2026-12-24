// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refused a task of a schedule, read once from the refusal's JSON detail. The words are chosen from this
// value, never from the server's keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';

/// Why a task was refused (the detail's `reason`), as far as the app has words of its own for it.
enum ScheduleRefusal {
  /// The task would wait for itself over the links of others.
  circle,
}

/// [details] (the refusal's JSON detail) read as a [ScheduleRefusal]; null when it names another reason or none.
ScheduleRefusal? scheduleRefusalFromJson(String? details) {
  if (details == null) return null;
  try {
    return switch (JsonReader.of(jsonDecode(details), context: 'schedule refusal').stringOrNull('reason')) {
      'circle' => ScheduleRefusal.circle,
      _ => null,
    };
  } on FormatException catch (e, st) {
    // a detail that is not this JSON names no reason: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'projects',
      'schedule refusal detail unread',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
