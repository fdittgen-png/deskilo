// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address and the public key of an installation, read from a client as the app builds it: a board set up from the app and a visitor
// who looks around both depend on it. A client signed in elsewhere refuses to be asked for its `auth`.
import 'package:deskilo/core/backend/data/installation_public_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final (name, client) in [
    ('the app\'s own client', SupabaseClient('https://one.example', 'public-key', authOptions: const AuthClientOptions(autoRefreshToken: false))),
    ('a client signed in elsewhere', SupabaseClient('https://one.example', 'public-key', accessToken: () async => 'token')),
  ]) {
    test('$name says its address and its key', () async {
      addTearDown(client.dispose);
      expect(installationPublicEndpoint(client), (server: 'https://one.example', publicKey: 'public-key'));
    });
  }
}
