// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/instance_responsibles.dart';
import '../domain/instance_trace_report.dart';
import '../domain/instance_trace_timings.dart';

/// #1829 — the instance owner and their delegates (0314). A server older
/// than 0314 answers "nobody is named" and refuses every change, never an
/// error the screen would have to explain.
class SupabaseInstanceRepository implements InstanceRepository {
  const SupabaseInstanceRepository(this._client);

  final SupabaseClient _client;

  Future<T> _call<T>(
    String fn,
    T Function(Object? json) parse,
    T missing, {
    Map<String, Object?>? params,
  }) async {
    try {
      return parse(await _client.rpc<Object?>(fn, params: params));
    } on PostgrestException catch (e, st) {
      if (isMissingFunction(e)) {
        TraceLogger.instance.warn(
          'instance',
          '$fn is absent on this server',
          error: e,
          stackTrace: st,
        );
        return missing;
      }
      rethrow;
    }
  }

  @override
  Future<InstanceResponsibles> responsibles() => _call(
    'instance_responsibles',
    InstanceResponsibles.fromJson,
    InstanceResponsibles.unavailable,
  );

  @override
  Future<DelegationOutcome> delegate(String email) => _call(
    'delegate_instance_role',
    DelegationOutcome.fromJson,
    DelegationOutcome.unavailable,
    params: {'p_email': email.trim()},
  );

  @override
  Future<bool> withdraw(String userId) => _call(
    'withdraw_instance_delegation',
    (j) => j is Map && j['status'] == 'withdrawn',
    false,
    params: {'p_user': userId},
  );

  @override
  Future<bool> claim() => _call(
    'claim_instance_ownership',
    (j) => j is Map && j['status'] == 'claimed',
    false,
  );

  @override
  Future<List<InstanceTraceReport>> traceReports({DateTime? before, String? number}) => _call(
    'instance_trace_reports_v1',
    (j) => [
      for (final row in (j as List?) ?? const [])
        InstanceTraceReport.fromJson(Map<String, Object?>.from(row as Map)),
    ],
    const [],
    params: {
      'p_limit': traceReportsPageSize,
      'p_before': before?.toUtc().toIso8601String(),
      // named only when asked for: a server of the last release knows the list without it
      'p_number': ?number,
    },
  );

  @override
  Future<TimingOverview> timingOverview({required DateTime since}) => _call(
    'instance_trace_timings_v1',
    TimingOverview.fromJson,
    TimingOverview.empty,
    params: {'p_from': since.toUtc().toIso8601String(), 'p_to': _until()},
  );

  @override
  Future<FormBreakdown> formBreakdown(String route, {required DateTime since}) => _call(
    'instance_trace_timings_v1',
    FormBreakdown.fromJson,
    FormBreakdown(route: route, parts: const [], longest: const []),
    params: {'p_from': since.toUtc().toIso8601String(), 'p_to': _until(), 'p_route': route},
  );

  @override
  Future<InstanceCapacity?> capacity() => _call('instance_capacity_v1', InstanceCapacity.fromJson, null);

  @override
  Future<InstanceCapacity?> setCapacity({required int limit, required bool takesNew}) => _call(
    'instance_capacity_set_v1',
    InstanceCapacity.fromJson,
    null,
    params: {'p_limit': limit, 'p_new_businesses': takesNew ? 'open' : 'closed'},
  );

  @override
  Future<InstallationJobs?> jobs() => _call('instance_jobs_v1', InstallationJobs.fromJson, null);

  @override
  Future<List<StuckBusiness>?> stuckBusinesses() => _call(
    'stuck_business_days_v1',
    (j) => [for (final row in (j as List?) ?? const []) StuckBusiness.fromJson(row)],
    null,
  );

  @override
  Future<LinkedServers?> linkedServers() => _call('instance_linked_servers_v1', LinkedServers.fromJson, null);

  @override
  Future<LinkedServers?> setLinkedServers(List<String> servers) =>
      _call('instance_linked_servers_set_v1', LinkedServers.fromJson, null, params: {'p_origins': servers});

  @override
  Future<List<BusinessAtRest>?> businessesAtRest() => _call(
    'operator_businesses_at_rest_v1',
    (j) => [for (final row in (j as List?) ?? const []) BusinessAtRest.fromJson(row)],
    null,
  );

  @override
  Future<BusinessLook?> lookAtBusiness(String business) =>
      _call('operator_business_look_v1', BusinessLook.fromJson, null, params: {'p_business': business});

  // both acts are called without the way out for a server that lacks them: the page then has no button for them
  @override
  Future<void> restBusiness(String id, {required RestReason reason, required String note}) =>
      _client.rpc<Object?>('operator_rest_business_v1', params: {'p_workspace_id': id, 'p_reason': reason.wire, 'p_note': note});

  @override
  Future<void> wakeBusiness(String id) =>
      _client.rpc<Object?>('operator_wake_business_v1', params: {'p_workspace_id': id});

  @override
  Future<List<OperatorOldRecords>?> oldRecords() => _call(
    'operator_old_records_v1',
    (j) => [for (final row in (j as List?) ?? const []) OperatorOldRecords.fromJson(row)],
    null,
  );

  @override
  Future<void> askOldRecords(String id) => _client.rpc<Object?>('operator_old_records_ask_v1', params: {'p_business': id});

  @override
  Future<ShownBusinesses?> shownBusinesses() => _call('operator_shown_businesses_v1', ShownBusinesses.fromJson, null);

  // the three acts are called without the way out for a server that lacks them: the page then has no button for them
  @override
  Future<void> saveLookScenario(Map<String, Object?> file) =>
      _client.rpc<Object?>('operator_save_look_scenario_v1', params: {'p_file': file});

  @override
  Future<void> showBusiness(String id, String scenario) =>
      _client.rpc<Object?>('operator_show_business_v1', params: {'p_workspace_id': id, 'p_scenario': scenario});

  @override
  Future<void> hideBusiness(String id) => _client.rpc<Object?>('operator_hide_business_v1', params: {'p_workspace_id': id});

  @override
  Future<String> movePass() async =>
      JsonReader.of(await _client.rpc<Object?>('operator_move_pass_v1'), context: 'operator_move_pass_v1').string('pass');

  // the window's end: far enough ahead that what arrives while the page is open is read too
  static String _until() => DateTime.utc(9999).toIso8601String();
}
