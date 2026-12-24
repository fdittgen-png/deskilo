// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door to the list of reads and to the export: the store the Demo keeps follows the server (every opening and every
// export leaves a read, one export per request id, the right asked at every call, reads of one time neither lost nor
// repeated), and the server's door passes the key of a page on as it came.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/mcp/mcp_operations.dart';
import 'package:deskilo/features/members/data/in_memory_client_records.dart';
import 'package:deskilo/features/members/data/supabase_client_record_repository.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_reads.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  late Set<ClientRecordRight> held;
  late String me;
  late InMemoryClientRecords store;

  setUp(() {
    held = {
      ClientRecordRight.read,
      ClientRecordRight.administer,
      ClientRecordRight.audit,
    };
    me = 'm-ada';
    store = InMemoryClientRecords(
      // one and the same time for every read
      now: () => DateTime.utc(2026, 12, 18, 9),
      writer: () => me,
      held: (_) => held,
      nameOf: (_, id) => id == 'm-ada' ? 'Ada' : null,
      isClient: (_, id) => id.startsWith('m-'),
    );
  });

  Future<String> record({String body = 'Prefers mornings'}) async {
    final id = await store.create('ws',
        memberId: 'm-client', purpose: 'Follow-up', category: ClientRecordCategory.operational, requestId: 'c');
    await store.writeNote(
        'ws',
        ClientNoteDraft(
            recordId: id, noteId: 'n', expectedRevision: 0, category: ClientRecordCategory.operational, body: body),
        requestId: 'w');
    return id;
  }

  Future<ClientRecordReadsPage> reads([Object? after]) =>
      store.reads('ws', ClientRecordReadsBy.client, 'm-client', after: after);

  Future<ClientRecordExport> export(String request, {String reason = 'Asked for it', String client = 'm-client'}) =>
      store.export('ws', memberId: client, reason: reason, requestId: request);

  test('a record, its list, its consents and an export each leave a read; reading the list leaves none', () async {
    final id = await record();
    await store.recordsOf('ws', 'm-client');
    await store.read('ws', id);
    await store.consentsOf('ws', 'm-client');
    await export('e');
    await reads();
    final page = await reads();
    expect([for (final r in page.items) r.kind], [
      ClientRecordReadKind.export,
      ClientRecordReadKind.consents,
      ClientRecordReadKind.record,
      ClientRecordReadKind.records,
    ]);
    expect([for (final r in page.items) r.revisions], [1, 0, 1, 0]);
    expect(page.items.first.readerName, 'Ada');
    expect(page.items.first.ground, ClientRecordGround.administrator);
    expect(page.next, isNull);
    final byReader = await store.reads('ws', ClientRecordReadsBy.reader, 'm-ada');
    expect(byReader.items, hasLength(4));
    expect((await store.reads('ws', ClientRecordReadsBy.reader, 'm-client')).items, isEmpty);
  });

  test('reads of one time over several pages: none lost, none repeated', () async {
    for (var i = 0; i < 120; i++) {
      await store.recordsOf('ws', 'm-client');
    }
    final ids = <String>[];
    Object? next;
    do {
      final page = await reads(next);
      ids.addAll([for (final r in page.items) r.id]);
      next = page.next;
    } while (next != null);
    expect(ids, hasLength(120));
    expect(ids.toSet(), hasLength(120));
    expect(reads({'id': 'x'}), _refused(DkCode.dko01));
  });

  test('a request sent again is one export and one more read; another reason or client is refused', () async {
    await record();
    final first = await export('e');
    final again = await export('e');
    expect(again.id, first.id);
    expect(again.bytes(), first.bytes());
    expect((await reads()).items.where((r) => r.kind == ClientRecordReadKind.export), hasLength(2));
    await expectLater(export('e', reason: 'Another'), _refused(DkCode.dkg07));
    await expectLater(export('e', client: 'm-other'), _refused(DkCode.dkg07));
    await expectLater(export('new', reason: ' '), _refused(DkCode.dko01));
    await expectLater(export('new', client: 'nobody'), _refused(DkCode.dkn01));
    me = 'm-bruno';
    await expectLater(export('e'), _refused(DkCode.dkg31));
  });

  test('the right is asked at every call: taken away, an answered export and the list are closed', () async {
    final id = await record();
    await export('e');
    held = {ClientRecordRight.audit};
    await expectLater(export('e'), _refused(DkCode.dkn01));
    await expectLater(store.recordsOf('ws', 'm-client'), _refused(DkCode.dkn01));
    await expectLater(store.read('ws', id), _refused(DkCode.dkn01));
    await expectLater(store.consentsOf('ws', 'm-client'), _refused(DkCode.dkn01));
    expect((await reads()).items, hasLength(1), reason: 'a refused opening is no read');
    held = {ClientRecordRight.administer};
    await expectLater(reads(), _refused(DkCode.dkn01));
  });

  test('a sensitive note stays with its author and the administrator', () async {
    final id = await store.create('ws',
        memberId: 'm-client',
        purpose: 'Private',
        category: ClientRecordCategory.sensitive,
        policyId: 'p',
        requestId: 'c');
    me = 'm-bruno';
    held = {ClientRecordRight.read};
    expect(await store.recordsOf('ws', 'm-client'), isEmpty);
    await expectLater(store.read('ws', id), _refused(DkCode.dkn01));
  });

  test('the file says what is left out, and its name says neither the client nor the reason', () async {
    await record(body: 'Grüße');
    final file = await export('e', reason: 'Asked by letter');
    final json = jsonDecode(utf8.decode(file.bytes())) as Map<String, Object?>;
    expect([for (final l in json['left_out']! as List<Object?>) (l! as Map)['what']], ['holds', 'reads']);
    expect(utf8.decode(file.bytes()), contains('Grüße'));
    expect(json.containsKey('replayed'), isFalse);
    expect(ClientRecordExport.fileName(DateTime(2026, 12, 18)), 'deskilo-client-record-2026-12-18.json');
    expect(() => ClientRecordExport.fromJson({...json}..remove('left_out')), throwsA(anything));
  });

  test('a word of a newer server is unknown, and an erased reader has no name', () {
    final read = ClientRecordRead.fromJson(const {
      'id': 'r', 'read_at': '2026-12-18T09:00:00.123456Z', 'member_id': 'm', 'reader_member_id': 'x',
      'reader_name': null, 'reach': 'by_delegation', 'read_kind': 'print', 'revision_ids': ['a'],
    });
    expect((read.kind, read.ground), (ClientRecordReadKind.unknown, ClientRecordGround.unknown));
    expect(read.readerName, isNull);
  });

  test('the server is asked by client or by reader, with the key of the page as it came', () async {
    final asked = <Map<String, Object?>>[];
    const key = {'read_at': '2026-12-18T09:00:00.123456+00:00', 'id': 'r-50'};
    final client = SupabaseClient('http://localhost', 'anon', httpClient: MockClient((request) async {
      asked.add({'path': request.url.pathSegments.last, ...jsonDecode(request.body) as Map<String, Object?>});
      return http.Response(jsonEncode({'items': <Object?>[], 'next': key}), 200,
          headers: {'content-type': 'application/json'}, request: request);
    }));
    addTearDown(client.dispose);
    final door = SupabaseClientRecordRepository(client);
    final page = await door.reads('ws', ClientRecordReadsBy.client, 'm-client');
    await door.reads('ws', ClientRecordReadsBy.reader, 'm-ada', after: page.next);
    expect(asked.first['path'], 'client_record_reads_v1');
    expect((asked.first['p_member_id'], asked.first['p_reader_member_id'], asked.first['p_after']), ('m-client', null, null));
    expect((asked.last['p_member_id'], asked.last['p_reader_member_id']), (null, 'm-ada'));
    expect(asked.last['p_after'], key);
  });

  test('no assistant reads the list, exports a record, holds one or names its policy: no operation is named for it and none asks the server for it', () {
    expect(mcpOperations.keys.where((o) => o.contains('client_record')), isEmpty);
    final sources = [
      for (final folder in const ['lib/core/mcp', 'lib/core/webmcp', 'supabase/functions/deskilo-mcp', 'supabase/functions/_shared'])
        for (final f in Directory(folder).listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart') || f.path.endsWith('.ts') || f.path.endsWith('.json')) f,
    ];
    expect(sources, isNotEmpty);
    expect([
      for (final f in sources)
        if (f.readAsStringSync().contains(RegExp('client_record_(export|reads|hold|policies|update)'))) f.path,
    ], isEmpty);
  });
}
