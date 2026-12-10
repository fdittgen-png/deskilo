// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- one personal host read (#2553 `my_reservations_page_v1`, #3634 `my_sessions_page_v1`): the function called
// on the host's own client, a refusal the host raises on purpose typed as the read's refusal, and an answer this app
// cannot read typed as malformed -- never shown as an empty list.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../backend/connected_target.dart';
import '../backend/connection_outcome.dart';
import '../backend/context_clients.dart';
import 'host_read.dart';

/// [function] called with [params] on [client] and its answer read by [decode]; the host's refusals named by
/// [refusalOf] and an unreadable answer are a [HostReadRefused], anything else is rethrown.
Future<T> hostReadRpc<T>(
  SupabaseClient client,
  String function,
  Map<String, Object?> params, {
  required HostReadFailure? Function(PostgrestException e) refusalOf,
  required T Function(Object? raw) decode,
}) async {
  final Object? raw;
  try {
    // consumer-contract: my_reservations_page_v1, my_sessions_page_v1
    raw = await client.rpc<Object?>(function, params: params);
  } on PostgrestException catch (e, st) {
    // trace-exempt: rethrown typed; the slot says which refusal.
    final failure = refusalOf(e);
    if (failure == null) rethrow;
    Error.throwWithStackTrace(HostReadRefused(failure, detail: e.message), st);
  }
  try {
    return decode(raw);
  } on JsonShapeException catch (e, st) {
    // trace-exempt: rethrown typed; a malformed answer is never shown as empty.
    Error.throwWithStackTrace(HostReadRefused(HostReadFailure.malformed, detail: '$e'), st);
  }
}

/// How a personal read retries. A typed refusal or any answer of the host
/// itself is final: asking again returns the same, and the default (ten
/// tries, minutes in all, in every provider that watches this one) would
/// hammer a host that said no. Only a transport failure is tried again,
/// twice and quickly.
Duration? personalReadRetry(int retryCount, Object error) {
  if (retryCount >= 2) return null;
  return switch (error) {
    HostReadRefused() || PostgrestException() => null,
    _ => Duration(milliseconds: 200 << retryCount),
  };
}

/// The verified host of [source]: the installation the app is signed in to
/// for a workspace of my personal home, else the [connected] installation
/// whose verified identity is the source's, through the existing resolver
/// ([resolverFor] the connected origin, null for the signed-in one). Not
/// connected here is the typed refusal, never another host's answer.
Future<ResolvedWorkspaceHost> resolvePersonalHost(
  PersonalSource source, {
  required Future<List<ConnectedInstallation>> Function() connected,
  required WorkspaceHostResolver Function(String? origin) resolverFor,
}) async {
  String? origin;
  if (!source.hostedHere) {
    for (final c in await connected()) {
      if (c.installationId == source.installationId) origin = c.endpoint.url;
    }
    if (origin == null) {
      throw HostReadRefused(
        HostReadFailure.hostUnavailable,
        detail: '${source.installationId} is not connected here',
      );
    }
  }
  return resolverFor(origin).resolve(source.workspaceIds.first);
}

/// The verified host of [source] through [hostOf]: a host that cannot be
/// reached, is unverified or answers as another installation is the typed
/// [HostReadFailure.hostUnavailable], never another host's client.
/// The caller releases the lease.
Future<ResolvedWorkspaceHost> verifiedPersonalHost(
  Future<ResolvedWorkspaceHost> Function(PersonalSource source) hostOf,
  PersonalSource source,
) async {
  final ResolvedWorkspaceHost host;
  try {
    host = await hostOf(source);
  } on UnverifiedInstallation catch (e, st) {
    // trace-exempt: rethrown typed; the slot says its host is unavailable.
    Error.throwWithStackTrace(
      HostReadRefused(HostReadFailure.hostUnavailable, detail: '$e'),
      st,
    );
  } on ConnectionFailure catch (e, st) {
    // trace-exempt: rethrown typed; the slot says its host is unavailable.
    Error.throwWithStackTrace(
      HostReadRefused(HostReadFailure.hostUnavailable, detail: '$e'),
      st,
    );
  }
  if (host.installationId != source.installationId) {
    host.lease?.release();
    throw HostReadRefused(
      HostReadFailure.hostUnavailable,
      detail: 'asked ${source.installationId}, answered ${host.installationId}',
    );
  }
  return host;
}
