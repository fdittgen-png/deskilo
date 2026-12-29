// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which installation answers at an address nobody is connected to yet: asked with the public key alone, over https, from that
// one origin, and without following a redirect.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/server_names.dart';
import '../net/net_timeouts.dart';
import '../trace/trace_logger.dart';
import 'backend_settings.dart';
import 'connection_outcome.dart';
import 'origin_only_client.dart';

/// The installation id the server at [endpoint] tells about itself. A [ConnectionFailure] says why there is none.
Future<String> installationIdAt(BackendEndpoint endpoint, {http.Client Function() transport = http.Client.new}) async {
  if (validateBackendEndpoint(endpoint.url, endpoint.key) != null) {
    throw ConnectionFailure(endpoint.url, ConnectionFailureReason.invalidEndpoint);
  }
  final client = SupabaseClient(
    endpoint.url,
    endpoint.key,
    httpClient: OriginOnlyClient(Uri.parse(endpoint.url).origin, transport()),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  try {
    final row = await client
        .from(ServerTable.installationIdentity)
        .select('installation_id')
        .single()
        .timeout(NetTimeouts.serverRead);
    return JsonReader.of(row, context: 'installation_identity').string('installation_id');
  } catch (e, st) {
    TraceLogger.instance.warn('connections', 'a server did not say which installation it is', error: e, stackTrace: st);
    Error.throwWithStackTrace(classifyConnectionError(e, source: endpoint.url), st);
  } finally {
    await client.dispose();
  }
}
