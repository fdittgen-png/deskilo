// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The records joined into the person's own membership, as one mixin composed into `SupabaseWorkspaceRepository`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/released_call.dart';
import '../../../core/parties/joined_records.dart';
import '../domain/my_joined_records_repository.dart';

/// Asks the server of the business. One from before the question joins no records a member would miss: it names none.
mixin SupabaseMyJoinedRecords implements MyJoinedRecordsRepository {
  /// The client of the class this is mixed into.
  SupabaseClient get client;

  /// The function of the server.
  static const _function = 'my_joined_records_v1';

  @override
  Future<JoinedRecords> fetchMyJoinedRecords(String workspaceId) => callOrReleased(
    client,
    function: _function,
    call: () async => _read(await client.rpc<Object?>('my_joined_records_v1', params: {'p_workspace': workspaceId})),
    released: () async => JoinedRecords.none,
  );

  /// Reads the answer, a list of pairs.
  static JoinedRecords _read(Object? answer) {
    if (answer is! List) throw const FormatException('$_function did not answer with a list');
    return JoinedRecords({
      for (final row in answer)
        if (JsonReader.of(row, context: _function) case final r) r.string('record_id'): r.string('joined_into'),
    });
  }
}
