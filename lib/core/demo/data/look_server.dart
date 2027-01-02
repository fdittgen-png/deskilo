// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'connected_installations.dart';

/// The server of a visit to the made-up businesses, and no other: a visitor has no account anywhere.
class LookServer extends FakeConnectedInstallations {
  LookServer(this._here);

  final SupabaseClient _here;

  @override
  Future<T> use<T>(String source, Future<T> Function(SupabaseClient) action) =>
      source.isEmpty ? action(_here) : super.use(source, action);
}
