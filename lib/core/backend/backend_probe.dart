// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1651, #4746 -- the connection test of a candidate server, before it is saved: what it found fact by fact, the two
// reads it makes behind a seam, and the table of answers a server can give.
import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../codes/pg_code.dart';
import '../data/server_names.dart';
import '../instance/schema_compatibility.dart';
import '../net/net_timeouts.dart';
import '../trace/trace_logger.dart';
import 'backend_endpoint.dart';
import 'schema_version.dart';

/// What a connection test found. The screen turns each into one
/// sentence — "it does not work" is useless when the cause could be a
/// typo, a wrong key, or a project whose schema was never installed.
enum BackendProbeResult {
  ok,
  unreachable,
  badKey,
  schemaMissing,

  /// #1312 — the schema is there, older than this app needs.
  behind,

  /// #1312 — the schema is newer than this app. Supported by the declared
  /// compatibility contract: an older app ignores what it does not know.
  ahead,

  /// #1651 — the host answered, and the answer fits no known shape: an
  /// unclassified PostgREST error, a redirect, a 5xx, a schema version
  /// that could not be read. Not verified, not refused — look before use.
  attention,
}

/// #1651 — one fact a probe established, or could not.
enum ProbeFacet { yes, no, unknown }

/// #1651 — what a probe actually found, fact by fact. The summary
/// [result] is derived from the facets, never the other way round, so
/// the UI can show "reached, key accepted, schema unknown" instead of a
/// green line that hides which half was never checked.
class BackendProbeReport {
  const BackendProbeReport({
    required this.result,
    required this.reachable,
    required this.keyAccepted,
    required this.schemaRecognised,
    required this.compatibility,
  });

  final BackendProbeResult result;
  final ProbeFacet reachable;
  final ProbeFacet keyAccepted;
  final ProbeFacet schemaRecognised;

  /// Null when the version was not read (unreachable, refused key,
  /// missing schema, unavailable marker).
  final SchemaCompatibility? compatibility;

  /// May this candidate be saved as the device's server? Only a schema
  /// this app can use — current, or newer under the declared contract.
  bool get usable =>
      result == BackendProbeResult.ok || result == BackendProbeResult.ahead;

  static const unreachable = BackendProbeReport(
    result: BackendProbeResult.unreachable,
    reachable: ProbeFacet.no,
    keyAccepted: ProbeFacet.unknown,
    schemaRecognised: ProbeFacet.unknown,
    compatibility: null,
  );
}

/// #1651 — the two reads a probe makes, behind a seam so a test can
/// answer them with every shape a server can produce.
abstract interface class BackendProbeTransport {
  /// One row of `workspaces`: DNS, TLS, the key and the schema in one go.
  Future<void> readOneWorkspace();

  /// `deskilo_schema_version()`; null when the function is absent.
  Future<int?> readVersion();

  Future<void> dispose();
}

typedef BackendProbeTransportFactory = BackendProbeTransport Function(
  BackendEndpoint endpoint,
);

/// A throwaway client on the candidate, sending the public key only.
/// Redirects are not followed: a host that answers "go elsewhere" is not
/// the host that was named, and the key must not travel to the elsewhere.
class SupabaseProbeTransport implements BackendProbeTransport {
  SupabaseProbeTransport(BackendEndpoint endpoint)
    : _client = SupabaseClient(
        endpoint.url,
        endpoint.key,
        httpClient: _NoRedirectClient(http.Client()),
      );

  final SupabaseClient _client;

  @override
  Future<void> readOneWorkspace() => _client
      .from(ServerTable.workspaces)
      .select('id')
      .limit(1)
      .timeout(NetTimeouts.serverRead);

  @override
  Future<int?> readVersion() => readSchemaVersion(_client);

  @override
  Future<void> dispose() => _client.dispose();
}

class _NoRedirectClient extends http.BaseClient {
  _NoRedirectClient(this._inner);
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.followRedirects = false;
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// Tries the candidate endpoint BEFORE it is saved, on a throwaway
/// client (the app's own singleton keeps pointing at the live server
/// until the next start). Reading one row of `workspaces` exercises the
/// whole path: DNS, TLS, the key, and whether this project actually
/// carries the app's schema. RLS returning an empty list is a SUCCESS —
/// it means the request was accepted and evaluated.
///
/// #1651 — an answer the probe cannot classify is [BackendProbeResult
/// .attention], never `ok`: "the project answered" used to be enough, and
/// a 5xx, a redirect or a permission error all read as green.
Future<BackendProbeReport> probeBackend(
  BackendEndpoint endpoint, {
  BackendProbeTransportFactory transport = SupabaseProbeTransport.new,
}) async {
  BackendProbeTransport? probe;
  try {
    probe = transport(endpoint);
    await probe.readOneWorkspace();
    try {
      final compatibility = compareSchema(await probe.readVersion());
      return BackendProbeReport(
        result: switch (compatibility) {
          SchemaCompatibility.behind => BackendProbeResult.behind,
          SchemaCompatibility.ahead => BackendProbeResult.ahead,
          SchemaCompatibility.current => BackendProbeResult.ok,
          SchemaCompatibility.unknown => BackendProbeResult.attention,
        },
        reachable: ProbeFacet.yes,
        keyAccepted: ProbeFacet.yes,
        schemaRecognised: ProbeFacet.yes,
        compatibility: compatibility,
      );
    } on SchemaVersionUnavailable catch (e, st) {
      TraceLogger.instance.warn(
        'backend',
        'probe could not read the schema version',
        error: e,
        stackTrace: st,
      );
      return const BackendProbeReport(
        result: BackendProbeResult.attention,
        reachable: ProbeFacet.yes,
        keyAccepted: ProbeFacet.yes,
        schemaRecognised: ProbeFacet.yes,
        compatibility: null,
      );
    }
  } on PostgrestException catch (e, st) {
    TraceLogger.instance.warn(
      'backend',
      'probe answered with an error: ${e.code}',
      error: e,
      stackTrace: st,
    );
    return classifyProbeError(e);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'backend',
      'probe could not reach the endpoint',
      error: e,
      stackTrace: st,
    );
    return BackendProbeReport.unreachable;
  } finally {
    await probe?.dispose();
  }
}

/// #1651 — what a PostgREST error says about the candidate. Pure, so the
/// table of answers is testable without a transport.
@visibleForTesting
BackendProbeReport classifyProbeError(PostgrestException e) {
  final code = e.code ?? '';
  final message = e.message.toLowerCase();
  if (code == PgCode.undefinedTable || message.contains('does not exist')) {
    return const BackendProbeReport(
      result: BackendProbeResult.schemaMissing,
      reachable: ProbeFacet.yes,
      keyAccepted: ProbeFacet.yes,
      schemaRecognised: ProbeFacet.no,
      compatibility: null,
    );
  }
  if (code == '401' ||
      code == PgCode.pgrstJwtExpired ||
      code == PgCode.pgrstJwtInvalid ||
      message.contains('api key') ||
      message.contains('jwt')) {
    return const BackendProbeReport(
      result: BackendProbeResult.badKey,
      reachable: ProbeFacet.yes,
      keyAccepted: ProbeFacet.no,
      schemaRecognised: ProbeFacet.unknown,
      compatibility: null,
    );
  }
  // A redirect, a 5xx, a permission error, an unknown code: the host is
  // there, and nothing else is established.
  return const BackendProbeReport(
    result: BackendProbeResult.attention,
    reachable: ProbeFacet.yes,
    keyAccepted: ProbeFacet.unknown,
    schemaRecognised: ProbeFacet.unknown,
    compatibility: null,
  );
}
