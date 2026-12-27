// SPDX-License-Identifier: AGPL-3.0-or-later
// The facts the server writes into the details of a refusal as one JSON object.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/trace_logger.dart';

/// The facts in the [details] of a refusal; null when they are no JSON object but plain words, as most refusals write them.
JsonReader? refusalFacts(Object? details) {
  if (details is Map) return JsonReader.of(details, context: 'refusal');
  if (details is! String || !details.startsWith('{')) return null;
  try {
    return JsonReader.of(jsonDecode(details), context: 'refusal');
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn('money', 'the facts of a refusal are no JSON', error: e, stackTrace: st);
    return null;
  }
}
