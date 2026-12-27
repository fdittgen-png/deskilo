// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Fees set, stated and read on the server. A read is repeated over a dropped connection; a command never is here: the
// commands send a lost one again under the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/retry.dart';
import '../../../core/data/server_names.dart' show ServerTable;
import '../domain/session_fee_on_confirm.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';

/// The [SessionFeePort] of a signed-in person.
class SupabaseSessionFees implements SessionFeePort {
  const SupabaseSessionFees(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionFeeRule>> rules(String workspaceId, {String? practitionerId}) async {
    final rows = await retryTransient(
      'session_fee_rules_v1',
      () => _client.rpc<Object?>(
        'session_fee_rules_v1',
        params: {'p_workspace_id': workspaceId, 'p_practitioner_id': practitionerId},
      ),
    );
    return [for (final row in rows! as List<Object?>) SessionFeeRule.fromJson(row)];
  }

  /// Sends [rule], a rule to keep or one to take back.
  Future<Object?> _rule(String workspaceId, String requestId, Map<String, Object?> rule) => _client.rpc<Object?>(
    'session_fee_rule_save_v1',
    params: {'p_workspace_id': workspaceId, 'p_request_id': requestId, 'p_rule': rule},
  );

  @override
  Future<SessionFeeRule> saveRule(String workspaceId, SessionFeeRuleDraft draft, {required String requestId}) async =>
      SessionFeeRule.fromJson(await _rule(workspaceId, requestId, draft.toJson()));

  @override
  Future<void> removeRule(String workspaceId, String ruleId, {required String requestId}) =>
      _rule(workspaceId, requestId, {'id': ruleId, 'remove': true});

  @override
  Future<SupplierFeeTerms> supplierTerms(String workspaceId, String supplierId) async => SupplierFeeTerms.fromRow(
    await retryTransient(
      'suppliers.fee_on_confirm',
      () => _client
          .from(ServerTable.suppliers)
          .select('fee_on_confirm, tax_identifier, tax_id_entered')
          .eq('workspace_id', workspaceId)
          .eq('id', supplierId)
          .single(),
    ),
  );

  @override
  Future<FeeStatementsRead> statements(String workspaceId, {DateTime? day, String? supplierId}) async =>
      FeeStatementsRead.fromJson(
        await retryTransient(
          'session_fee_statements_v1',
          () => _client.rpc<Object?>(
            'session_fee_statements_v1',
            params: {
              'p_workspace_id': workspaceId,
              'p_day': day == null ? null : isoDay(day),
              'p_supplier_id': supplierId,
            },
          ),
        ),
      );

  @override
  Future<FeeAnswer> propose(
    String workspaceId, {
    required String supplierId,
    required DateTime day,
    required String requestId,
  }) async => FeeAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_fee_statement_propose_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_supplier_id': supplierId,
        'p_day': isoDay(day),
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<FeeAnswer> changeLine(
    String workspaceId, {
    required String statementId,
    required int revision,
    required FeeLineChange change,
    required String requestId,
  }) async => FeeAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_fee_statement_line_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_statement_id': statementId,
        'p_revision': revision,
        'p_request_id': requestId,
        'p_line': change.toJson(),
      },
    ),
  );

  @override
  Future<FeeAnswer> confirm(
    String workspaceId, {
    required String statementId,
    required int revision,
    required String requestId,
    FeeConfirmation how = const FeeConfirmation(),
  }) async => FeeAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_fee_statement_confirm_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_statement_id': statementId,
        'p_revision': revision,
        'p_request_id': requestId,
        'p_leave_open': how.leaveOpen,
        'p_accept_difference_minor': how.acceptDifferenceMinor,
        'p_replace_rejected': how.replaceRejected,
      },
    ),
  );

  @override
  Future<FeeAnswer> linkInvoice(
    String workspaceId, {
    required String statementId,
    required String purchaseId,
    required String requestId,
    int? acceptDifferenceMinor,
  }) async => FeeAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_fee_statement_link_invoice_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_statement_id': statementId,
        'p_purchase_id': purchaseId,
        'p_request_id': requestId,
        'p_accept_difference_minor': acceptDifferenceMinor,
      },
    ),
  );

  @override
  Future<List<MyFeeStatement>> mine(String workspaceId) async {
    final rows = await retryTransient(
      'session_fee_my_statements_v1',
      () => _client.rpc<Object?>('session_fee_my_statements_v1', params: {'p_workspace_id': workspaceId}),
    );
    return [for (final row in rows! as List<Object?>) MyFeeStatement.fromJson(row)];
  }
}
