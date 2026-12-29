// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server nobody is connected to is asked who it is: at its own address alone, with the public key, and a server that sends the
// question elsewhere or answers nothing gives no id.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connection_outcome.dart';
import 'package:deskilo/core/backend/installation_asked.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _there = BackendEndpoint('https://new-server.example.com', 'sb_publishable_demo0new0server0only000');

/// A connection that failed for [reason].
Matcher _failed(ConnectionFailureReason reason) => throwsA(isA<ConnectionFailure>().having((f) => f.reason, 'reason', reason));

void main() {
  test('the id comes from the address itself, and no redirect is followed', () async {
    http.BaseRequest? seen;
    final id = await installationIdAt(_there, transport: () => MockClient((request) async {
      seen = request;
      return http.Response(jsonEncode({'installation_id': 'abc'}), 200, request: request);
    }));
    expect(id, 'abc');
    expect(seen!.url.origin, _there.url);
    expect(seen!.url.path, endsWith('/installation_identity'));
    expect(seen!.followRedirects, isFalse);
  });

  test('a server that sends the question elsewhere, or is not reached, gives no id', () async {
    await expectLater(
      installationIdAt(_there, transport: () => MockClient((request) async => http.Response('', 302,
          headers: {'location': 'https://elsewhere.example.com'}, request: request))),
      throwsA(isA<ConnectionFailure>()),
    );
    await expectLater(
      installationIdAt(_there, transport: () => MockClient((_) async => throw const SocketException('off'))),
      _failed(ConnectionFailureReason.unavailable),
    );
  });

  test('an address without https and a secret key are not sent anywhere', () async {
    for (final endpoint in const [
      BackendEndpoint('http://new-server.example.com', 'sb_publishable_demo0new0server0only000'),
      BackendEndpoint('https://new-server.example.com', 'sb_secret_demo0new0server0only00000'),
    ]) {
      var asked = 0;
      await expectLater(
        installationIdAt(endpoint, transport: () => MockClient((_) async {
          asked++;
          return http.Response('{}', 200);
        })),
        _failed(ConnectionFailureReason.invalidEndpoint),
      );
      expect(asked, 0);
    }
  });
}
