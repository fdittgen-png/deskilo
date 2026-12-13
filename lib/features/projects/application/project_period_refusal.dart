// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5011 -- a project's change of dates refused because entries would fall
// outside them (DKG11, `entries`, 1165): how many, read once
// from the refusal's keys so the editor says the number, never the server's
// words.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';

/// How many entries the refused dates would leave outside the project, or
/// null when [error] is not that refusal or names no count.
int? entriesOutsideProject(Object error) {
  if (serverErrorCode(error) != DkCode.dkg11) return null;
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    // only the refusal of entries outside the dates names `entries`
    final n = JsonReader.of(jsonDecode(raw), context: DkCode.dkg11).intOrNull('entries');
    return n != null && n > 0 ? n : null;
  } on Object catch (e, st) {
    // a detail that is not this JSON names no count: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'projects',
      'period refusal detail unread',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}
