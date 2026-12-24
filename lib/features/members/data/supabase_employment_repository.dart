// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment over its four functions; no table is read. A refusal and a lost answer pass through untouched.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/employment.dart';
import '../domain/employment_repository.dart';

/// The employment of the business on its server.
class SupabaseEmploymentRepository implements EmploymentRepository {
  const SupabaseEmploymentRepository(this._client);

  final SupabaseClient _client;

  /// The items the reader answers for [memberId], or for everybody without one.
  Future<List<Employment>> _items(String workspaceId, String? memberId) async {
    final answer = await _client.rpc<Object?>(
      'employment_terms_v1',
      params: {'p_workspace_id': workspaceId, 'p_member_id': memberId},
    );
    return [
      for (final item in JsonReader.of(answer, context: 'employment_terms_v1').requiredList('items')) Employment.fromJson(item),
    ];
  }

  /// Sends the command [rpc] and answers the number under [key].
  Future<int> _command(String rpc, String key, Map<String, Object?> params) async =>
      JsonReader.of(await _client.rpc<Object?>(rpc, params: params), context: rpc).integer(key);

  /// What every command is sent: the business, and what the change carries.
  Map<String, Object?> _head(String workspaceId, EmploymentChange change) => {
    'p_workspace_id': workspaceId,
    'p_request_id': change.requestId,
    'p_member_id': change.memberId,
    'p_follows': change.follows,
  };

  @override
  Future<List<Employment>> all(String workspaceId) => _items(workspaceId, null);

  @override
  Future<Employment> of(String workspaceId, String memberId) async => (await _items(workspaceId, memberId)).single;

  @override
  Future<int> saveTerm(
    String workspaceId,
    EmploymentChange change, {
    String? termId,
    required DateTime? validFrom,
    DateTime? validUntil,
    EmploymentPay pay = const EmploymentPay(),
  }) => _command('employment_term_save_v1', 'revision', {
    ..._head(workspaceId, change),
    'p_term_id': termId,
    'p_valid_from': validFrom == null ? null : isoDay(validFrom),
    'p_valid_until': validUntil == null ? null : isoDay(validUntil),
    'p_monthly_amount_minor': pay.monthlyAmountMinor,
    'p_currency_code': pay.currencyCode,
    'p_pay_basis': pay.basis,
    'p_due_day': pay.dueDay,
    'p_employee_number': pay.employeeNumber,
  });

  @override
  Future<int> end(
    String workspaceId,
    EmploymentChange change, {
    required DateTime until,
  }) => _command('employment_end_v1', 'revision', {
    ..._head(workspaceId, change),
    'p_until': isoDay(until),
  });

  @override
  Future<int> saveAccount(
    String workspaceId,
    EmploymentChange change, {
    required String holder,
    required String iban,
    required String bic,
  }) => _command('employee_bank_save_v1', 'account_revision', {
    ..._head(workspaceId, change),
    'p_account_holder': holder,
    'p_iban': iban,
    'p_bic': bic,
  });
}
