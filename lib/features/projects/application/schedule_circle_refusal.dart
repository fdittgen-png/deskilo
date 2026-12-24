// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A task refused because it would wait for itself over the links of others (DKG11, `links`, `circle`): the form offers no
// such task, but somebody else may have linked them since it was opened.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';

/// Whether [error] is the server's refusal of a link that would close a circle.
bool closesCircle(Object error) {
  if (serverErrorCode(error) != DkCode.dkg11) return false;
  final raw = serverErrorDetails(error);
  if (raw == null) return false;
  try {
    return JsonReader.of(jsonDecode(raw), context: DkCode.dkg11).stringOrNull('reason') == 'circle';
  } on FormatException catch (e, st) {
    // a detail that is not this JSON names no reason: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'projects',
      'schedule refusal detail unread',
      error: e,
      stackTrace: st,
    );
    return false;
  }
}
