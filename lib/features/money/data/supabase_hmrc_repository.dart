// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/hmrc_submission.dart';

/// #2470 — the HMRC submission over `hmrc_connection_v1` (0649) and the
/// `accounting-connect` function's `authorize` and `hmrc_submit` actions.
/// No answer carries a token.
class SupabaseHmrcRepository implements HmrcRepository {
  const SupabaseHmrcRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<HmrcState> state(String workspaceId) async => HmrcState.fromJson(
    await _client.rpc<Object?>(
      'hmrc_connection_v1',
      params: {'p_workspace_id': workspaceId},
    ),
  );

  @override
  Future<Uri> startConnect(String workspaceId, String issuerSiteId) async {
    final response = await _client.functions.invoke(
      'accounting-connect',
      body: {
        'action': 'authorize',
        'workspace_id': workspaceId,
        'issuer_site_id': issuerSiteId,
        'target_id': 'hmrc_mtd',
        'display_name': 'HMRC',
      },
    );
    final data = response.data;
    final url = data is Map ? Uri.tryParse('${data['authorize_url']}') : null;
    if (url == null || !url.hasScheme) {
      throw const FormatException('accounting-connect: no HMRC sign-in page');
    }
    return url;
  }

  @override
  Future<CommandOutcome<HmrcFiling>> submit({
    required String declarationId,
    required String connectionId,
    required Map<String, num> boxes,
    required HmrcClientValues client,
    String? recoveryMarker,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'accounting-connect',
        body: {
          'action': 'hmrc_submit',
          'connection_id': connectionId,
          'declaration_id': declarationId,
          'boxes': boxes,
          'client': client.toJson(),
          'recovery_marker': recoveryMarker,
        },
      );
      final data = response.data;
      final receipt = data is Map ? HmrcReceipt.fromJson(data['receipt']) : null;
      if (receipt == null || receipt.formBundleNumber.isEmpty) {
        // A success without a receipt is not a filing.
        return hmrcUnconfirmed(code: 'NO_RECEIPT');
      }
      return hmrcFiled(receipt);
    } on FunctionException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'hmrc submit answered ${e.status}',
        stackTrace: st,
      );
      return hmrcOutcomeOfRefusal(e.status, e.details);
    } on Object catch (e, st) {
      // A dropped connection, a timeout: the return may have reached HMRC.
      // It is unconfirmed, never "you may not file".
      TraceLogger.instance.warn(
        'money',
        'hmrc submit failed (${e.runtimeType})',
        stackTrace: st,
      );
      return hmrcUnconfirmed(code: 'CLIENT');
    }
  }
}

const _refusalOfError = <String, HmrcRefusal>{
  'hmrc_not_configured': HmrcRefusal.notConfigured,
  'connect_hmrc_first': HmrcRefusal.notConnected,
  'wrong_registration': HmrcRefusal.wrongRegistration,
  'sign_in_again': HmrcRefusal.signInAgain,
  'figures_differ_from_return': HmrcRefusal.figuresDiffer,
  'return_not_computable': HmrcRefusal.figuresDiffer,
  'acquisition_not_supported': HmrcRefusal.acquisitionNotSupported,
  'no_open_obligation': HmrcRefusal.noOpenObligation,
  'already_submitted': HmrcRefusal.alreadySubmitted,
  'not_authorised': HmrcRefusal.notAuthorised,
  'refused': HmrcRefusal.refused,
  'invalid_return': HmrcRefusal.refused,
  'busy': HmrcRefusal.busy,
  'in_flight': HmrcRefusal.inFlight,
  'accepted_for_other_figures': HmrcRefusal.acceptedForOtherFigures,
  'chosen_date': HmrcRefusal.chosenDate,
  'unreachable': HmrcRefusal.unreachable,
  'token': HmrcRefusal.signInAgain,
  'submission_unavailable': HmrcRefusal.unreachable,
};

/// The outcome a non-2xx answer of the function stands for, read by its
/// `error` and never by the status alone. Public so the mapping is tested
/// without a network.
@visibleForTesting
CommandOutcome<HmrcFiling> hmrcOutcomeOfRefusal(int status, Object? details) {
  final body = JsonReader.orEmpty(details, context: 'accounting-connect');
  final error = body.stringOr('error');
  final code = body.stringOr('code');
  if (error == 'accepted_not_recorded') {
    return hmrcAcceptedNotRecorded(HmrcReceipt.fromJson(details is Map ? details['receipt'] : null));
  }
  if (error == 'unconfirmed' || status == 504) return hmrcUnconfirmed(code: code);
  if (error == 'fraud_headers_missing') {
    final missing = details is Map ? details['missing'] : null;
    return hmrcRefused(
      HmrcRefusal.fraudHeadersMissing,
      missing: [for (final m in missing is List ? missing : const []) '$m'],
    );
  }
  final known = _refusalOfError[error];
  // No answer at all (status 0: the connection dropped) or a server fault
  // that names nothing we know may have come after the post: unconfirmed,
  // not a safe "nothing is filed".
  if (known == null && (status < 100 || status >= 500)) {
    return hmrcUnconfirmed(code: status < 100 ? 'CLIENT' : code);
  }
  return hmrcRefused(
    known ?? (status == 403 ? HmrcRefusal.notAllowed : HmrcRefusal.other),
    code: code,
  );
}
