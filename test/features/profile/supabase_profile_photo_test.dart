// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5152 — the profile photo is a Storage object and the column that names
// it. Set uploads to a new path, moves the column, then removes the old
// object; clear empties the column first, then removes the object. A
// failure half-way leaves the photo the column names in place.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/features/profile/data/supabase_profile_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Server {
  _Server({this.columnFails = false});

  final bool columnFails;
  String? column = 'u1/avatar';
  final objects = <String>{'u1/avatar'};
  final log = <String>[];

  SupabaseClient client() => SupabaseClient(
        'https://canonical.example',
        'test-key',
        httpClient: MockClient(_answer),
      );

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    http.Response json(Object? body, [int status = 200]) => http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
          request: request,
        );
    if (path == '/rest/v1/profiles' && request.method == 'GET') {
      return json({'avatar_path': column});
    }
    if (path == '/rest/v1/profiles' && request.method == 'PATCH') {
      final next = (jsonDecode(request.body) as Map)['avatar_path'] as String?;
      log.add('column $next');
      if (columnFails) return json({'message': 'refused'}, 500);
      column = next;
      return json(null, 204);
    }
    const objectPrefix = '/storage/v1/object/avatars/';
    if (path.startsWith(objectPrefix) && request.method == 'POST') {
      final name = path.substring(objectPrefix.length);
      log.add('upload $name');
      objects.add(name);
      return json({'Key': 'avatars/$name'});
    }
    if (path == '/storage/v1/object/avatars' && request.method == 'DELETE') {
      final names = ((jsonDecode(request.body) as Map)['prefixes'] as List)
          .cast<String>();
      log.add('remove ${names.join(',')}');
      objects.removeAll(names);
      return json([
        for (final n in names) {'name': n},
      ]);
    }
    return json({'message': 'unexpected $path'}, 404);
  }
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  SupabaseProfilePhoto photo(_Server server) {
    final client = server.client();
    addTearDown(client.dispose);
    return SupabaseProfilePhoto(client, 'u1', newId: () => 'n1');
  }

  test('a new photo goes to a new path, then the column, then the old file '
      'is removed', () async {
    final server = _Server();
    await photo(server).set(bytes: bytes, contentType: 'image/png');

    expect(server.log,
        ['upload u1/avatar-n1', 'column u1/avatar-n1', 'remove u1/avatar']);
    expect(server.column, 'u1/avatar-n1');
    expect(server.objects, {'u1/avatar-n1'});
  });

  test('a column update that fails after the upload keeps the earlier photo '
      'named and stored', () async {
    final server = _Server(columnFails: true);
    await expectLater(
      photo(server).set(bytes: bytes, contentType: 'image/png'),
      throwsA(isA<PostgrestException>()),
    );

    expect(server.column, 'u1/avatar');
    expect(server.objects, contains('u1/avatar'),
        reason: 'the earlier photo is never overwritten nor removed');
    expect(server.log, isNot(contains('remove u1/avatar')));
  });

  test('clear empties the column first, then removes the file', () async {
    final server = _Server();
    await photo(server).clear();

    expect(server.log, ['column null', 'remove u1/avatar']);
    expect(server.column, isNull);
    expect(server.objects, isEmpty);
  });

  test('a clear whose column update fails keeps the file the column names',
      () async {
    final server = _Server(columnFails: true);
    await expectLater(
      photo(server).clear(),
      throwsA(isA<PostgrestException>()),
    );

    expect(server.column, 'u1/avatar');
    expect(server.objects, {'u1/avatar'});
  });
}
