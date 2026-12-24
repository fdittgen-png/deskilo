// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal of client records over its two functions of the server. A refusal and a lost answer pass through
// untouched; the commands decide what they mean.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/client_record_disposal.dart';

/// The live disposal, on the business's own client.
class SupabaseClientRecordDisposal implements ClientRecordDisposalRepository {
  const SupabaseClientRecordDisposal(this._client);

  final SupabaseClient _client;

  @override
  Future<DisposalPreview> preview(String workspaceId, {DateTime? day}) async => DisposalPreview.fromJson(
    await _client.rpc<Object?>('client_record_disposal_preview_v1', params: {
      'p_workspace_id': workspaceId,
      'p_day': day == null ? null : isoDay(day),
    }),
  );

  @override
  Future<DisposalAnswer> run(String workspaceId, List<DueRecord> records, {required String requestId}) async =>
      DisposalAnswer.fromJson(
        await _client.rpc<Object?>('client_record_disposal_run_v1', params: {
          'p_workspace_id': workspaceId,
          'p_request_id': requestId,
          'p_records': [
            for (final DueRecord(:record) in records)
              {
                'record_id': record.recordId,
                'revision': record.revision,
                'note_revisions': record.noteRevisions,
                'policy_version': record.policyVersion,
              },
          ],
        }),
      );
}
