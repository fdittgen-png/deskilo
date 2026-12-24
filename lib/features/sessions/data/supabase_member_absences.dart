// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The absences through the server's own functions; no table is read.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/member_absences.dart';

/// The absences of a business on its server.
class SupabaseMemberAbsences implements MemberAbsencePort {
  const SupabaseMemberAbsences(this._client);

  final SupabaseClient _client;

  /// The absence a command answers with.
  Future<MemberAbsence> _command(String function, Map<String, Object?> params) async =>
      MemberAbsence.fromJson(await _client.rpc<Object?>(function, params: params));

  @override
  Future<MemberAbsence> request(String workspaceId, {required String requestId, required AbsenceWish wish}) =>
      _command('absence_request_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_kind': wish.kind.wire,
        'p_first_day': absenceDay(wish.first),
        'p_last_day': absenceDay(wish.last),
        'p_part': wish.part.wire,
        'p_member_id': wish.memberId,
      });

  @override
  Future<MemberAbsence> report(
    String workspaceId, {
    required String requestId,
    required AbsenceKind kind,
    String? memberId,
  }) => _command('absence_report_v1', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_kind': kind.wire,
    'p_member_id': memberId,
  });

  @override
  Future<MemberAbsence> extend(
    String workspaceId, {
    required String requestId,
    required String absenceId,
    required DateTime until,
  }) => _command('absence_extend_v1', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_absence_id': absenceId,
    'p_until': absenceDay(until),
  });

  @override
  Future<MemberAbsence> comeBack(String workspaceId, {required String requestId, required String absenceId}) =>
      _command('absence_return_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_absence_id': absenceId,
      });

  @override
  Future<MemberAbsence> withdraw(String workspaceId, {required String requestId, required String absenceId}) =>
      _command('absence_withdraw_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_absence_id': absenceId,
      });

  @override
  Future<List<MemberAbsence>> absences(String workspaceId, {required DateTime from, required DateTime to}) async {
    final rows = await _client.rpc<Object?>(
      'absences_v1',
      params: {'p_workspace_id': workspaceId, 'p_from': absenceDay(from), 'p_to': absenceDay(to)},
    );
    return [for (final row in JsonReader({'absences': rows}, context: 'absences_v1').requiredList('absences')) MemberAbsence.fromJson(row)];
  }

  @override
  Future<List<TouchedSession>> sessions(String workspaceId, {required String absenceId}) async {
    final answer = await _client.rpc<Object?>(
      'absence_sessions_v1',
      params: {'p_workspace_id': workspaceId, 'p_absence_id': absenceId},
    );
    final read = JsonReader.of(answer, context: 'absence_sessions_v1');
    return [for (final row in read.requiredList('sessions')) TouchedSession.fromJson(row)];
  }

  @override
  Future<AbsenceKind> kind(String workspaceId, {required String absenceId}) async {
    final answer = await _client.rpc<Object?>(
      'absence_kind_v1',
      params: {'p_workspace_id': workspaceId, 'p_absence_id': absenceId},
    );
    final word = JsonReader.of(answer, context: 'absence_kind_v1').string('kind');
    return AbsenceKind.values.firstWhere((k) => k.wire == word, orElse: () => AbsenceKind.other);
  }
}
