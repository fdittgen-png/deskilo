// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the first day that is counted by the time booked on it is read from the business's row; a server that does
// not send it has the rule not yet, and that is no error.
import 'package:deskilo/features/workspace/data/supabase_workspace_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads rows only: nothing here asks a server.
class _Rows with SupabaseWorkspaceRows {
  @override
  SupabaseClient get client => throw UnimplementedError();
}

void main() {
  const row = <String, dynamic>{
    'id': 'ws-1',
    'name': 'Atelier',
    'country_code': 'FR',
    'currency_code': 'EUR',
    'timezone': 'Europe/Paris',
    'invite_code': 'x',
  };

  test('the day is the date the row names', () {
    final workspace = _Rows().workspaceFromRow({...row, 'whole_day_counts_two_from': '2027-02-01'});
    expect(workspace.wholeDayCountsTwoFrom, DateTime(2027, 2));
  });

  test('a row without it is a business of an older server', () {
    expect(_Rows().workspaceFromRow(row).wholeDayCountsTwoFrom, isNull);
  });
}
