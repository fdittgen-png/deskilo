// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The client of a workspace that cannot be reached right now. A provider
// answers with it instead of throwing, so its build completes: a provider
// whose build throws keeps the subscriptions of its earlier builds (Riverpod
// 3.4.3 and 3.5.0), and the graph then grows with every change for as long
// as the workspace stays refused.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'connection_outcome.dart';

/// A [SupabaseClient] that reaches no server: every use throws [failure],
/// the typed reason the workspace's installation cannot be used.
///
/// The refusal reaches a caller where it asks for data, as an outage would,
/// and never falls back to another installation.
class RefusedClient implements SupabaseClient {
  /// A client that answers every use with [failure].
  const RefusedClient(this.failure);

  /// Why the installation cannot be used.
  final ConnectionFailure failure;

  /// Two refusals of the same installation for the same reason are equal, so
  /// a context that is refused again rebuilds nothing that watches the
  /// client.
  @override
  bool operator ==(Object other) =>
      other is RefusedClient &&
      other.failure.source == failure.source &&
      other.failure.reason == failure.reason;

  @override
  int get hashCode => Object.hash(failure.source, failure.reason);

  @override
  Object? noSuchMethod(Invocation invocation) => throw failure;
}
