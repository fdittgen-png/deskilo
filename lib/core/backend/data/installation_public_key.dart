// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the installation as a device outside the app reaches it: its address and its public key, read from the client
// the app is signed in with. Null while the key is not known.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// The address and public key of the installation [client] talks to, or null without a key.
({String server, String publicKey})? installationPublicEndpoint(SupabaseClient client) {
  final key = client.rest.headers['apikey'];
  return key == null || key.isEmpty ? null : (server: Uri.parse(client.rest.url).origin, publicKey: key);
}
