// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3 -- the strict adapter of `my_sessions_page_v1` (1143), beside the one of the place bookings: it asks the
// host a source names through that host's own verified client (the same resolver, so a host not connected here or
// answering as another installation is refused, never another host's answer), decodes the page strictly and attaches
// the zone of each business from the same host. A refusal the host raises on purpose is typed; an older host that has
// no such read says so (unsupported), never zero sessions.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/context_clients.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/host_read.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../../../core/trace/trace_logger.dart';
import '../../reservations/data/host_my_reservations_repository.dart' show verifiedMyReservationsHost;
import '../../reservations/domain/my_reservations.dart' show MyReservationsSource;
import '../domain/my_sessions.dart';

class HostMySessionsRepository implements MySessionsRepository {
  const HostMySessionsRepository({required this.hostOf});

  /// The verified host of a source, with its own client.
  final Future<ResolvedWorkspaceHost> Function(MyReservationsSource source) hostOf;

  @override
  Future<MySessionsPage> page(MyReservationsSource source, HostQuery query) async {
    final host = await verifiedMyReservationsHost(hostOf, source);
    try {
      final page = await _page(host.client, query);
      return page.withZones(await _zones(host.client, page));
    } finally {
      host.lease?.release();
    }
  }

  Future<MySessionsPage> _page(SupabaseClient client, HostQuery query) async {
    final Object? raw;
    try {
      raw = await client.rpc<Object?>('my_sessions_page_v1', params: query.toRpcParams());
    } on PostgrestException catch (e, st) {
      // trace-exempt: rethrown typed; the slot says which refusal.
      final failure = refusalOfMySessions(e);
      if (failure == null) rethrow;
      Error.throwWithStackTrace(HostReadRefused(failure, detail: e.message), st);
    }
    try {
      return MySessionsPage.decode(raw);
    } on JsonShapeException catch (e, st) {
      // trace-exempt: rethrown typed; a malformed answer is never shown as empty.
      Error.throwWithStackTrace(HostReadRefused(HostReadFailure.malformed, detail: '$e'), st);
    }
  }

  /// The zone of each business [page] names, from the same host's own rows. A failed read leaves the page without
  /// zones: its days are then the device's, and the sessions are still shown.
  Future<Map<String, String>> _zones(SupabaseClient client, MySessionsPage page) async {
    final ids = {for (final i in page.items) i.workspaceId}.toList();
    if (ids.isEmpty) return const {};
    try {
      final rows = await fetchConfigurationList(
        table: ServerTable.workspaces,
        build: () =>
            client.from(ServerTable.workspaces).select('id, timezone').inFilter('id', ids).order('id', ascending: true),
      );
      return {
        for (final row in rows)
          if (row['id'] is String && row['timezone'] is String) row['id'] as String: row['timezone'] as String,
      };
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the zones of my sessions\' businesses were not read', error: e, stackTrace: st);
      return const {};
    }
  }
}

/// The refusals `my_sessions_page_v1` raises on purpose (DKN01: nobody signed in or an assistant; DKN02: a window or
/// cursor that does not hold), an older host without the read, and the registry's missing personal row. Anything else
/// is not a refusal.
HostReadFailure? refusalOfMySessions(PostgrestException e) => switch (e.code) {
  PgCode.pgrstFunctionNotFound => HostReadFailure.unsupported,
  DkCode.dkn01 => HostReadFailure.forbidden,
  DkCode.dkn02 => HostReadFailure.invalid,
  PgCode.raiseException when e.message.contains('unknown setting') => HostReadFailure.misconfigured,
  _ => null,
};
