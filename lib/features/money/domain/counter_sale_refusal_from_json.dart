// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the detail of a refused counter sale says, read once. The words are chosen from these values
// (counter_sale_refusal_words.dart), never from the server's own keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';

/// What a refusal's detail says: its reason, plain or as the JSON's `reason`, and the facts the words use.
class CounterSaleRefusalDetail {
  /// A detail that gives [reason], empty when it names none.
  const CounterSaleRefusalDetail(this.reason, {this.number, this.waitsFor});

  /// The server's word for why; empty when the detail names none.
  final String reason;

  /// The receipt already issued for the same sale.
  final String? number;

  /// The code of what stops the finish of a signed sale.
  final String? waitsFor;
}

/// Reads [details]; text that is not a JSON object is the reason itself.
CounterSaleRefusalDetail counterSaleRefusalFromJson(String? details) {
  final raw = (details ?? '').trim();
  if (!raw.startsWith('{')) return CounterSaleRefusalDetail(raw);
  try {
    final r = JsonReader.of(jsonDecode(raw), context: 'counter sale refusal');
    return CounterSaleRefusalDetail(
      r.stringOrNull('reason') ?? '',
      number: r.stringOrNull('number'),
      waitsFor: r.stringOrNull('waits_for'),
    );
  } on Object catch (e, st) {
    // cut or foreign text names no reason: the code's general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a counter sale refusal was not read',
      error: e,
      stackTrace: st,
    );
    return const CounterSaleRefusalDetail('');
  }
}
