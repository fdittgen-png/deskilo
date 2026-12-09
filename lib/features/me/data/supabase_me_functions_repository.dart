// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- what the person's Me space shows, on their personal home: my_me_functions_v1 and set_my_me_function_v1
// (1136).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/me_functions.dart';

class SupabaseMeFunctionsRepository implements MeFunctionsRepository {
  const SupabaseMeFunctionsRepository(this._client);

  final SupabaseClient _client;

  static Set<MeFunction> _hidden(Object? answer) => meFunctionsOf(
    JsonReader.of(answer, context: 'my Me functions').list('hidden'),
  );

  @override
  Future<Set<MeFunction>> hidden() async =>
      _hidden(await _client.rpc<Object?>('my_me_functions_v1'));

  @override
  Future<Set<MeFunction>> set(
    MeFunction function, {
    required bool shown,
  }) async => _hidden(
    await _client.rpc<Object?>(
      'set_my_me_function_v1',
      params: {'p_function': function.wire, 'p_shown': shown},
    ),
  );
}
