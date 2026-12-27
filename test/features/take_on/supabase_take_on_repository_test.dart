// SPDX-License-Identifier: AGPL-3.0-or-later
// Bringing a file through the server: what is sent, what is read, and each refusal as its typed form.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/take_on/data/supabase_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_in_use.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';

const _file = TakeOnFile(
  kind: TakeOnKind.items,
  name: 'items.xlsx',
  sha256: 'abc',
  lines: [
    TakeOnLine(3, {'key': 'A1', 'name': 'Chair'}),
  ],
);

const _answer = {
  'batch_id': 'b',
  'kind': 'items',
  'file_name': 'items.xlsx',
  'state': 'applying',
  'counts': {'rows': 9, 'accepted': 5, 'refused': 1, 'known': 1},
  'left': 2,
  'to_write': 3,
  'written': 2,
  'replayed': true,
  'not_for_sale': {'count': 4, 'names': ['Beans', 'Cups', 'Lids']},
};

/// What taking back answers when nothing is in the way: the same and two keys more.
final _undone = {..._answer, 'state': 'undoing', 'in_use_count': 0, 'in_use': <Object?>[]};

/// The sources of every function of the server that takes a file on.
final _sql = {
  for (final file in Directory('supabase/schema/functions').listSync().whereType<File>())
    if (file.uri.pathSegments.last.startsWith('take_on_')) file.uri.pathSegments.last: file.readAsStringSync(),
};

/// The parameters of the function [name], as the server declares them.
Set<String> _parameters(String name) {
  final head = RegExp(r'FUNCTION public\.\w+\((.*?)\)\n', dotAll: true).firstMatch(_sql['$name.sql']!)!.group(1)!;
  return {for (final m in RegExp(r'(?:^|, )(p_\w+) ').allMatches(head)) m.group(1)!};
}

void main() {
  late List<http.Request> sent;

  /// The repository against a server that answers [body] with [status].
  SupabaseTakeOnRepository answering(Object? body, {int status = 200, Map<String, String> headers = const {}}) {
    sent = [];
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((request) async {
        sent.add(request);
        return http.Response(
          jsonEncode(body),
          status,
          request: request,
          headers: {'content-type': 'application/json', ...headers},
        );
      }),
    );
    addTearDown(client.dispose);
    return SupabaseTakeOnRepository(client);
  }

  /// What a call meets when the server refuses it with [code] and [detail].
  Future<Object> refusal(String code, [Object? detail]) async {
    final body = {
      'code': code,
      'message': 'words',
      'details': detail == null ? null : jsonEncode(detail),
      'hint': null,
    };
    try {
      await answering(body, status: 400).check('ws', 'b');
    } on TakeOnFailure catch (failure) {
      return failure;
    }
    return 'nothing';
  }

  test('each call sends exactly the parameters of its function', () async {
    final repository = answering(_undone);
    await repository.stage('ws', _file, requestId: 'r');
    await repository.check('ws', 'b');
    await repository.apply('ws', 'b');
    await repository.undo('ws', 'b');
    expect(
      [for (final request in sent) request.url.pathSegments.last],
      ['take_on_stage_v1', 'take_on_check_v1', 'take_on_apply_v1', 'take_on_undo_v1'],
    );
    for (final request in sent) {
      final body = (jsonDecode(request.body) as Map).cast<String, Object?>();
      expect(body.keys.toSet(), _parameters(request.url.pathSegments.last), reason: request.url.path);
    }
    expect(jsonDecode(sent.last.body), {'p_workspace': 'ws', 'p_batch': 'b'});
    expect(jsonDecode(sent.first.body), {
      'p_workspace': 'ws',
      'p_request_id': 'r',
      'p_kind': 'items',
      'p_file_name': 'items.xlsx',
      'p_sha256': 'abc',
      'p_rows': [
        {'line': '3', 'key': 'A1', 'name': 'Chair'},
      ],
    });
  });

  test('reads where the server stands', () async {
    final now = await answering(_answer).check('ws', 'b');
    expect(
      (now.batchId, now.kind, now.fileName, now.state),
      ('b', TakeOnKind.items, 'items.xlsx', TakeOnState.applying),
    );
    expect(now.counts, const TakeOnCounts(rows: 9, accepted: 5, refused: 1, known: 1));
    expect((now.left, now.toWrite, now.written, now.replayed), (2, 3, 2, true));
    expect(now.notForSale.count, 4);
    expect(now.notForSale.names, ['Beans', 'Cups', 'Lids']);
    final older = await answering({..._answer}..remove('not_for_sale')).check('ws', 'b');
    expect(older.notForSale.count, 0);
    final newer = await answering({..._answer, 'kind': 'machines', 'state': 'resting'}).check('ws', 'b');
    expect((newer.kind, newer.state), (null, TakeOnState.unknown));
  });

  test('reads how far a file is taken back, and what is in the way', () async {
    final (:standing, :inUse) = await answering(_undone).undo('ws', 'b');
    expect((standing.state, standing.left, standing.toWrite, standing.written), (TakeOnState.undoing, 2, 3, 2));
    expect(standing.counts, const TakeOnCounts(rows: 9, accepted: 5, refused: 1, known: 1));
    expect(inUse, isNull);

    final stopped = await answering({
      ..._answer,
      'in_use_count': 1180,
      'in_use': [
        {
          'line': 7,
          'key': 'A1',
          'record_id': 'r',
          'used_by': ['invoice', 'moon', 'other'],
        },
      ],
    }).undo('ws', 'b');
    final record = stopped.inUse!.records.single;
    expect((stopped.inUse!.count, record.line, record.key, record.recordId), (1180, 7, 'A1', 'r'));
    expect(record.usedBy, {TakeOnUse.invoice, TakeOnUse.unknown, TakeOnUse.other});
  });

  test('the uses are the ones of the server', () {
    final words = RegExp(r"(?:then|else) '(\w+)'").allMatches(_sql['take_on_use_word.sql']!).map((m) => m[1]);
    expect({for (final use in TakeOnUse.values) use.name}, {...words, 'unknown'});
  });

  test('the states and the verdicts are the ones of the server', () {
    final migrations = [
      // found by its name: the number is given when the migration is handed in
      for (final file in Directory('supabase/migrations').listSync().whereType<File>())
        if (RegExp(r'_take_on(_undo)?\.sql$').hasMatch(file.path)) file.readAsStringSync(),
    ].join();
    Set<String> of(String column) => {
      for (final m in RegExp('$column in \\(([^)]*)\\)\\)').allMatches(migrations))
        for (final word in RegExp("'(\\w+)'").allMatches(m.group(1)!)) word.group(1)!,
    };
    expect({for (final s in TakeOnState.values) s.name}, {...of('state'), 'unknown'});
    expect({for (final v in TakeOnVerdict.values) v.name}, {...of('verdict'), 'unknown'});
  });

  test('every refusal of a whole call has its typed form', () async {
    // what the functions say about the call itself, never about a value of a line
    final named = <(String, String)>{
      for (final source in _sql.values)
        for (final m in RegExp(r'"field": "(\w+)", "reason": "(\w+)"').allMatches(source)) (m[1]!, m[2]!),
      for (final source in _sql.values)
        for (final m in RegExp(r"'field', '(\w+)', 'reason', '(\w+)'").allMatches(source)) (m[1]!, m[2]!),
    }.where((r) => const {'kind', 'rows', 'sha256', 'file_name', 'batch'}.contains(r.$1)).toSet();
    expect({for (final r in TakeOnRefusal.values) (r.field, r.reason)}, named);
    for (final why in TakeOnRefusal.values) {
      final failure = await refusal(DkCode.dkg11, {'field': why.field, 'reason': why.reason});
      expect(failure, isA<TakeOnRefused>().having((f) => f.why, 'why', why));
    }
  });

  test('a refusal carries what the server named beside it', () async {
    final columns = await refusal(DkCode.dkg11, {
      'field': 'rows',
      'reason': 'unknown_columns',
      'columns': ['colour', 'size'],
    });
    expect((columns as TakeOnRefused).columns, ['colour', 'size']);
    final many = await refusal(DkCode.dkg11, {'field': 'rows', 'reason': 'too_many', 'rows': 12000, 'max': 10000});
    expect(((many as TakeOnRefused).rows, many.max), (12000, 10000));
    final line = await refusal(DkCode.dkg11, {'field': 'rows', 'reason': 'malformed', 'line': 4});
    expect((line as TakeOnRefused).line, 4);
  });

  test('no right, no connection and anything else are told apart', () async {
    expect(await refusal(DkCode.dkn01), isA<TakeOnNotAllowed>());
    expect(await refusal(PgCode.insufficientPrivilege), isA<TakeOnNotAllowed>());
    expect(await refusal(PgCode.queryCanceled), isA<TakeOnNotReached>());
    expect(await refusal(DkCode.dkg30), isA<TakeOnFailed>());
    expect(await refusal(DkCode.dkg11, {'field': 'moon', 'reason': 'full'}), isA<TakeOnFailed>());
    expect(await refusal(DkCode.dkg11), isA<TakeOnFailed>());
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((_) async => throw const SocketException('gone')),
    );
    addTearDown(client.dispose);
    await expectLater(SupabaseTakeOnRepository(client).check('ws', 'b'), throwsA(isA<TakeOnNotReached>()));
    await expectLater(answering('no object').check('ws', 'b'), throwsA(isA<TakeOnFailed>()));
  });

  test('reads the files of a business, the newest first', () async {
    final repository = answering([
      {
        'id': 'b',
        'kind': 'stock',
        'file_name': 's.csv',
        'state': 'undone',
        'counts': <String, Object?>{},
        'brought_at': '2026-12-20T08:00:00Z',
        'emptied_at': null,
      },
    ], headers: contentRange(1));
    final batch = (await repository.batches('ws')).single;
    expect(
      (batch.kind, batch.state, batch.counts.rows, batch.emptiedAt),
      (TakeOnKind.stock, TakeOnState.undone, 0, null),
    );
    final asked = sent.first.url.queryParameters;
    expect((asked['workspace_id'], asked['order']), ('eq.ws', 'brought_at.desc.nullslast,id.asc.nullslast'));
  });

  group('the lines that wait of a file whose adding stopped', () {
    /// The list of two files, the first one in the state applying, with [count] as the server's answer to the count.
    Future<List<TakeOnBatch>> read(http.Response Function(http.Request request) count) {
      sent = [];
      final client = SupabaseClient(
        'http://localhost:54321',
        'anon',
        httpClient: MockClient((request) async {
          sent.add(request);
          if (request.url.path.endsWith('take_on_rows')) return count(request);
          return http.Response(
            jsonEncode([
              for (final state in ['applying', 'applied'])
                {
                  'id': state,
                  'kind': 'items',
                  'file_name': '$state.csv',
                  'state': state,
                  'counts': {'rows': 9, 'accepted': 9},
                  'brought_at': '2026-12-20T08:00:00Z',
                  'emptied_at': null,
                },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json', ...contentRange(2)},
          );
        }),
      );
      addTearDown(client.dispose);
      return SupabaseTakeOnRepository(client).batches('ws');
    }

    test('are counted for it and for no other, without a line', () async {
      final files = await read((r) => http.Response('', 200, request: r, headers: contentRange(0, total: 780)));
      expect([for (final file in files) file.waiting], [780, null]);
      final counted = sent.where((r) => r.url.path.endsWith('take_on_rows')).single;
      final asked = counted.url.queryParameters;
      expect(counted.method, 'HEAD');
      expect((asked['batch_id'], asked['verdict'], asked['record_id']), ('eq.applying', 'eq.accepted', 'is.null'));
    });

    test('are not known when they could not be counted, and the list stays', () async {
      final files = await read((r) => http.Response('', 500, request: r));
      expect([for (final file in files) (file.fileName, file.waiting)], [('applying.csv', null), ('applied.csv', null)]);
    });
  });

  test('the lines with a note are counted for the person who asks, and a count that fails is no number', () async {
    final counted = answering(7);
    expect(await counted.remarked('ws', 'b'), 7);
    expect(sent.single.url.path, endsWith('/rpc/take_on_remarked_v1'));
    expect(jsonDecode(sent.single.body), {'p_workspace': 'ws', 'p_batch': 'b'});
    expect(_parameters('take_on_remarked_v1'), {'p_workspace', 'p_batch'});
    expect(await answering(null, status: 500).remarked('ws', 'b'), isNull);
  });

  test('reads the lines page by page and by filter', () async {
    Map<String, Object?> row(int line) => {
      'line': line,
      'key': 'K$line',
      'data': line == 2 ? null : {'key': 'K$line', 'name': 'Chair'},
      'verdict': line == 4 ? null : 'refused',
      'refusal': line == 4
          ? null
          : {'code': DkCode.dkg11, 'field': 'key', 'reason': 'repeated', 'line': 1, 'message': 'words'},
      'remarks': [
        {
          ...{'alike': 'phone', 'record_id': 'c', 'kind': 'customer_contact', 'strength': 'could_be', 'relation': 'works_for'},
          ...{'name': 'Con Tact', 'of': {'kind': 'customer', 'id': 'm', 'name': 'Dupont'}},
        },
        // a record the server does not name, one of a kind this build does not know, and a reason it has no words for
        {'alike': 'stars', 'record_id': 's', 'kind': 'customer', 'strength': 'probably', 'relation': 'same'},
        {'alike': 'name', 'record_id': 'x', 'kind': 'robot', 'strength': 'probably', 'relation': 'same', 'name': 'X'},
      ],
      'record_id': null,
      'applied_at': null,
    };
    final repository = answering({
      'more': true,
      'lines': [row(2), row(3)],
    });
    final page = await repository.lines('ws', 'b', filter: TakeOnFilter.remarked, after: 1, limit: 2);
    expect((page.rows.length, page.more), (2, true));
    expect(
      [for (final row in page.rows) row.values],
      [
        null,
        {'key': 'K3', 'name': 'Chair'},
      ],
    );
    expect((page.rows.first.refusal!.reason, page.rows.first.refusal!.otherLine), ('repeated', 1));
    final [contact, unnamed] = page.rows.first.remarks;
    expect(
      (contact.kind, contact.id, contact.name, contact.reason, contact.strength, contact.relation, contact.of, contact.ofId),
      (
        PersonHitKind.customerContact, 'c', 'Con Tact', 'phone', PersonHitStrength.couldBe, //
        PersonHitRelation.worksFor, 'Dupont', 'm',
      ),
    );
    expect((unnamed.id, unnamed.name, unnamed.reason, unnamed.strength), ('s', '', 'stars', PersonHitStrength.probably));
    expect(sent.single.url.path, endsWith('/rpc/take_on_lines_v1'));
    final asked = jsonDecode(sent.single.body) as Map<String, Object?>;
    expect(asked, {'p_workspace': 'ws', 'p_batch': 'b', 'p_filter': 'remarked', 'p_after': 1, 'p_limit': 2});
    expect(_parameters('take_on_lines_v1'), asked.keys.toSet());

    final all = answering({
      'more': false,
      'lines': [row(4)],
    });
    expect((await all.allLines('ws', 'b', filter: TakeOnFilter.known)).single.verdict, null);
    expect((jsonDecode(sent.single.body) as Map)['p_filter'], 'known');
  });

  test('all lines are asked for until the server says there are no more', () async {
    final after = <int>[];
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((request) async {
        final from = (jsonDecode(request.body) as Map)['p_after'] as int;
        after.add(from);
        final lines = [
          for (var n = from + 1; n <= from + 2 && n <= 5; n++) {'line': n, 'key': 'K$n', 'remarks': <Object?>[]},
        ];
        final body = jsonEncode({'more': from + 2 < 5, 'lines': lines});
        return http.Response(body, 200, request: request, headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final rows = await SupabaseTakeOnRepository(client).allLines('ws', 'b');
    expect([for (final row in rows) row.line], [1, 2, 3, 4, 5]);
    expect(after, [0, 2, 4]);
  });

  test('the key of a line of stock is written as the server writes it', () {
    expect(_sql['take_on_rows_store.sql'], contains('jsonb_build_array(left(name, 100), left(place, 500))::text'));
    expect(TakeOnRow.stockKey('A "1"', 'MAIN'), r'["A \"1\"", "MAIN"]');
  });
}
