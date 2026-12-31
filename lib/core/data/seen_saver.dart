// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sends a save that names what its form showed (SeenChanges) to the function that compares it.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../backend/write_may_be_saved.dart';
import '../codes/dk_code.dart';
import '../failure/saved_as_seen.dart';
import '../ids/request_id.dart';
import '../trace/trace_logger.dart';
import 'released_call.dart';
import 'server_error.dart';

/// The saves of one repository. A save whose answer is not known is the same request when it is sent again.
class SeenSaver {
  SeenSaver(this._client);

  final SupabaseClient _client;

  /// The request ids of the saves whose answer is not known, by what each of them says.
  final Map<String, String> _open = {};

  /// Saves [changes] of the record named in [record] with [function]; [ValuesChangedMeanwhile] when one of them moved. A server
  /// without the function gets [released], the save of the last release.
  Future<Object?> save(
    String function, {
    required Map<String, Object?> record,
    required SeenChanges changes,
    required Future<Object?> Function() released,
  }) => callOrReleased(_client, function: function, call: () => _send(function, record, changes), released: released);

  /// One attempt, under the id of an earlier one that said the same and was not answered.
  Future<Object?> _send(String function, Map<String, Object?> record, SeenChanges changes) async {
    final said = jsonEncode([function, record, changes.seen, changes.changed]);
    try {
      // consumer-contract: save_supplier_v2, save_supplier_terms_v2, supplier_contact_save_v2, set_invoice_pdf_template_v2
      final saved = await _client.rpc<Object?>(function, params: {
        ...record,
        'p_request_id': _open[said] ??= newRequestId(),
        'p_seen': changes.seen,
        'p_changes': changes.changed,
      });
      _open.remove(said);
      return saved;
    } on Object catch (e, st) {
      if (!writeMayBeSaved(e)) _open.remove(said);
      final moved = serverErrorCode(e) == DkCode.dk409 ? ValuesChangedMeanwhile.fromDetail(_detail(e), seen: changes.seen) : null;
      if (moved != null) Error.throwWithStackTrace(moved, st);
      rethrow;
    }
  }

  /// The detail of the refusal [error] as the server words it; null when it has none that can be read.
  Object? _detail(Object error) {
    final text = serverErrorDetails(error);
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException catch (e, st) {
      TraceLogger.instance.log(TraceLevel.warn, 'backend', 'the detail of a refused save could not be read', error: e, stackTrace: st);
      return null;
    }
  }
}
