// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes over the server's three functions. Every rule is the server's; this side sends, reads, and turns a
// refusal into its type.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/customer_item_code.dart';

/// The customers' codes on the server.
class SupabaseCustomerItemCodes implements CustomerItemCodesPort {
  const SupabaseCustomerItemCodes(this._client);

  final SupabaseClient _client;

  /// Runs [ask]; a refusal is thrown as its type, anything else as it came.
  Future<T> _asked<T>(String code, Future<T> Function() ask) async {
    try {
      return await ask();
    } on Object catch (e, stack) {
      final refusal = customerCodeFailureOf(e, code: code);
      if (refusal == null) rethrow;
      Error.throwWithStackTrace(refusal, stack);
    }
  }

  @override
  Future<List<CustomerItemCode>> codes(String workspaceId, {String? customerId, String? itemId}) => _asked('', () async {
    final rows = await _client.rpc<Object?>(
      'customer_item_codes_v1',
      params: {'p_workspace_id': workspaceId, 'p_customer_id': customerId, 'p_item_id': itemId},
    );
    return rows is List ? [for (final row in rows) CustomerItemCode.fromJson(row)] : const [];
  });

  @override
  Future<({String id, int revision})> save(
    String workspaceId,
    CustomerItemCodeDraft draft, {
    String? codeId,
    int? expectedRevision,
    required String requestId,
  }) => _asked('', () async {
    final r = JsonReader.of(
      await _client.rpc<Object?>('save_customer_item_code_v1', params: {
        'p_workspace_id': workspaceId,
        'p_code_id': codeId,
        'p_expected_revision': expectedRevision,
        'p_request_id': requestId,
        'p_code': draft.toJson(),
      }),
      context: 'save_customer_item_code_v1',
    );
    return (id: r.string('code_id'), revision: r.integer('revision'));
  });

  @override
  Future<CodeMeaning> resolve(String workspaceId, String customerId, String code) => _asked(
    code.trim(),
    () async => CodeMeaning.fromJson(
      await _client.rpc<Object?>(
        'customer_item_code_resolve_v1',
        params: {'p_workspace_id': workspaceId, 'p_customer_id': customerId, 'p_code': code},
      ),
    ),
  );
}

/// The refusal [error] is, for a question about [code]; null when it is none of the customers' codes.
@visibleForTesting
CustomerCodeFailure? customerCodeFailureOf(Object error, {String code = ''}) => switch (serverErrorCode(error)) {
  DkCode.dkn01 => const CustomerCodesDenied(),
  DkCode.dkg01 => const CustomerCodesOff(),
  DkCode.dkg04 => const CustomerCodeGone(),
  DkCode.dkg10 => const CustomerCodeStale(),
  DkCode.dkg11 => _refused(serverErrorDetails(error), code),
  _ => null,
};

/// What the [details] of a refused field say: the field with its reason, or the articles a code fits.
CustomerCodeFailure _refused(String? details, String code) {
  final facts = _factsOf(details);
  final articles = facts?.raw('articles');
  if (facts != null && articles is List) {
    return CustomerCodeAmbiguous(code, facts.objects('articles', (a) {
      final variant = a.stringOrNull('variant_id');
      return (
        article: CodeArticle(id: a.string('item_id'), name: a.stringOr('name')),
        variant: variant == null ? null : (id: variant, label: a.stringOr('variant')),
        unit: a.stringOrNull('unit'),
      );
    }));
  }
  return CustomerCodeRefused(facts?.stringOr('field') ?? '', CustomerCodeReason.fromWire(facts?.stringOrNull('reason')));
}

/// The facts of a refusal; null when [details] are no JSON object.
JsonReader? _factsOf(String? details) {
  if (details == null) return null;
  try {
    return JsonReader.of(jsonDecode(details), context: 'customer code refusal');
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn('money', 'the facts of a refused customer code are no JSON', error: e, stackTrace: st);
    return null;
  }
}
