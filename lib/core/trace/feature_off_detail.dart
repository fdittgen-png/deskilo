// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import '../codes/dk_code.dart';
import 'trace_logger.dart';

/// The key of the function the server named when it refused with [code] because a function is switched off, as
/// {"feature": "nfcBadges"} in [details]; null for any other refusal and where none is named.
String? featureOffKeyOf(String code, String? details) {
  if (code != DkCode.dkg01 || details == null) return null;
  try {
    return switch (jsonDecode(details)) {
      {'feature': final String key} when key.isNotEmpty => key,
      _ => null,
    };
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'ui', 'the detail of a function that is off was not read', error: e, stackTrace: st);
    return null;
  }
}
