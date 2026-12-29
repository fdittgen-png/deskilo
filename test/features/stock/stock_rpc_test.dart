// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4401 -- the invariant: every stock function is called through one helper, a refusal of the server
// becomes its typed failure the same way for every caller (the six sites that had no mapping included), an
// answer of the wrong shape throws naming the function, and anything that is not a refusal of ours is
// rethrown as it came. Over a canned HTTP answer, as the other data tests.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/trace/refusal_text.dart' show refusalCodeOf;
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/stock/data/stock_rpc.dart';
import 'package:deskilo/features/stock/data/supabase_item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';

/// A client whose server answers with [answer].
SupabaseClient _client(http.Response Function(http.Request) answer) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient((request) async {
    final r = answer(request);
    return http.Response(r.body, r.statusCode, headers: r.headers, request: request);
  }),
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

/// The helper over such a client.
StockRpc _rpc(http.Response Function(http.Request) answer) => StockRpc(_client(answer));

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response _refused(String code, [String message = 'refused', Object? details]) =>
    _json(400, {'code': code, 'message': message, 'details': details, 'hint': null});

void main() {
  test('an answer is returned as it came, an object and a list by their shape', () async {
    expect(await _rpc((_) => _json(200, {'a': 1})).object('f_v1', {}), {'a': 1});
    expect(await _rpc((_) => _json(200, [1, 2])).list('f_v1', {}), [1, 2]);
    expect(await _rpc((_) => _json(200, 7)).run('f_v1', {}), 7);
  });

  test('an answer of the wrong shape throws, naming the function', () async {
    await expectLater(
      _rpc((_) => _json(200, [1])).object('stock_x_v1', {}),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('stock_x_v1'))),
    );
    await expectLater(
      _rpc((_) => _json(200, {'a': 1})).list('stock_y_v1', {}),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('stock_y_v1'))),
    );
  });

  test('a refusal of the server is its typed failure, for run, object and list alike', () async {
    final rpc = _rpc((_) => _refused(DkCode.dkg10));
    await expectLater(rpc.run('f_v1', {}), throwsA(isA<StockConfigStale>()));
    await expectLater(rpc.object('f_v1', {}), throwsA(isA<StockConfigStale>()));
    await expectLater(rpc.list('f_v1', {}), throwsA(isA<StockConfigStale>()));
    await expectLater(_rpc((_) => _refused(DkCode.dkg08)).run('f_v1', {}), throwsA(isA<StockConfigInUse>()));
    await expectLater(_rpc((_) => _refused(DkCode.dkg03, 'only 2 on hand')).run('f_v1', {}), throwsA(isA<StockNotEnough>()));
    await expectLater(
      _rpc((_) => _refused(DkCode.dkg11, 'x', jsonEncode({'field': 'name', 'reason': 'taken'}))).run('f_v1', {}),
      throwsA(isA<StockConfigRefused>().having((e) => e.field, 'field', 'name')),
    );
  });

  // #4411 -- a code the stock table does not know leaves the boundary as the
  // app's own refusal with its code, never as the SDK's type.
  test('a refusal that is not one of ours is the app refusal with its code', () async {
    await expectLater(
      _rpc((_) => _refused(PgCode.insufficientPrivilege, 'permission denied')).run('f_v1', {}),
      throwsA(isA<Refusal>().having((e) => e.code, 'code', PgCode.insufficientPrivilege)),
    );
  });

  test('a group refused for a missing right arrives with the code the form of an item reads', () async {
    final refused = SupabaseItemGroups(_client((_) => _refused(DkCode.dkn01, 'not allowed to change what an item costs or sells for')))
        .assign('ws-1', requestId: 'r-1', itemId: 'i-1', expectedRevision: 1, groupId: 'g-1');
    await expectLater(refused, throwsA(isA<Refusal>().having((e) => refusalCodeOf(e).code, 'code', DkCode.dkn01)));
  });

  test('guard maps a refusal of any read, a table included', () async {
    final rpc = _rpc((_) => _refused(DkCode.dkg10));
    await expectLater(rpc.guard('a read', () async => throw const PostgrestException(message: 'm', code: DkCode.dkg10)), throwsA(isA<StockConfigStale>()));
    expect(await rpc.guard('a read', () async => 3), 3);
  });

  // #4411 -- a failure that is not a refusal is logged once, at error, with
  // the error passed as an error (the redactor and the network classification
  // see it), and rethrown as it came.
  test('a failure that is not a refusal is one error entry with its error', () async {
    final logger = TraceLogger();
    final previous = TraceLogger.instance;
    TraceLogger.instance = logger;
    addTearDown(() => TraceLogger.instance = previous);
    final rpc = _rpc((_) => _json(200, 1));
    await expectLater(
      rpc.guard('a stock read', () async => throw StateError('a defect')),
      throwsA(isA<StateError>()),
    );
    final entries = [
      for (final e in logger.entries)
        if (e.area == 'stock') e,
    ];
    expect(entries, hasLength(1));
    expect(entries.single.level, TraceLevel.error);
    expect(entries.single.error, isNotNull);
  });

  test('a refusal is logged at warn with its error', () async {
    final logger = TraceLogger();
    final previous = TraceLogger.instance;
    TraceLogger.instance = logger;
    addTearDown(() => TraceLogger.instance = previous);
    await expectLater(
      _rpc((_) => _refused(DkCode.dkg10)).run('f_v1', {}),
      throwsA(isA<StockConfigStale>()),
    );
    final entry = logger.entries.singleWhere((e) => e.area == 'stock');
    expect(entry.level, TraceLevel.warn);
    expect(entry.error, isNotNull);
  });

  // #4401 -- a configuration list is read page by page and refused past the cap, never cut; a list that grows with
  // the business is read page by page to its end, however long; both end with the last row counted, never at the
  // server's own row cap.
  SupabaseClient pagedClient(int total, {List<Uri>? asked}) => SupabaseClient(
    'http://localhost',
    'anon',
    httpClient: MockClient((request) async {
      asked?.add(request.url);
      final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
      final limit = int.parse(request.url.queryParameters['limit']!);
      final n = (total - offset).clamp(0, limit);
      return http.Response(jsonEncode([for (var i = 0; i < n; i++) {'id': '${offset + i}'}]), 200,
          headers: {'content-type': 'application/json', ...contentRange(n, offset: offset, total: total)}, request: request);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  test('a configuration list longer than the cap is refused, not cut', () async {
    final client = pagedClient(StockRpc.listCap + 1);
    await expectLater(
      StockRpc(client).rows('stock_locations', () => client.from('stock_locations').select('id').order('id')),
      throwsA(isA<StockListTooLong>().having((e) => e.cap, 'cap', StockRpc.listCap)),
    );
  });

  test('a configuration list within the cap is read whole, page by page', () async {
    final asked = <Uri>[];
    final client = pagedClient(1200, asked: asked);
    final rows = await StockRpc(client).rows('stock_locations', () => client.from('stock_locations').select('id').order('id'));
    expect(rows, hasLength(1200));
    expect({for (final r in rows) r['id']}, hasLength(1200), reason: 'no row repeated across pages');
    expect(asked.length, greaterThan(1), reason: 'more than one page was asked');
  });

  test('a list that grows with the business is read to its end, past the configuration cap', () async {
    final client = pagedClient(StockRpc.listCap + 1000);
    final rows = await StockRpc(client).pages('services', () => client.from('services').select('id').order('id'));
    expect(rows, hasLength(StockRpc.listCap + 1000));
  });
}
