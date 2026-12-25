// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business without an emblem is the usual case: reading its emblem asks the server for nothing that is not there, so
// the page of a new business loads without an error. One with an emblem gets the picture, and a refused folder is
// no emblem.
import 'dart:convert';

import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  /// Reads the emblem of the business "ws" from a server whose folder answers [folder] with [status], and tells what it
  /// was asked.
  Future<(List<int>?, List<String>)> read(Object folder, {int status = 200}) async {
    final asked = <String>[];
    final client = SupabaseClient(
      'https://dev.invalid',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        asked.add('${request.method} ${request.url.path}');
        if (request.url.path.contains('/object/list/')) {
          expect(jsonDecode(request.body), containsPair('prefix', 'ws/brand'));
          return http.Response(jsonEncode(folder), status, request: request, headers: {'content-type': 'application/json'});
        }
        return http.Response.bytes([1, 2, 3], 200, request: request);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    return (await SupabaseWorkspaceRepository(client).fetchWorkspaceEmblem('ws'), asked);
  }

  const list = 'POST /storage/v1/object/list/floor-plans';

  test('a business without an emblem: the folder is read, and no picture is asked for', () async {
    final (emblem, asked) = await read(<Object>[]);
    expect(emblem, isNull);
    expect(asked, [list]);
  });

  test('another file in the folder is no emblem', () async {
    final (emblem, asked) = await read([{'name': 'emblem.png.old', 'id': 'a'}]);
    expect(emblem, isNull);
    expect(asked, [list]);
  });

  test('a business with an emblem gets its picture', () async {
    final (emblem, asked) = await read([{'name': 'emblem.png', 'id': 'a'}]);
    expect(emblem, [1, 2, 3]);
    expect(asked, [list, 'GET /storage/v1/object/floor-plans/ws/brand/emblem.png']);
  });

  test('a folder that may not be read is no emblem and no fault', () async {
    final (emblem, asked) = await read({'message': 'denied', 'error': 'Unauthorized', 'statusCode': '403'}, status: 400);
    expect(emblem, isNull);
    expect(asked, [list]);
  });
}
