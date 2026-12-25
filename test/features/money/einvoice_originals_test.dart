// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The originals of the received invoices, read for an archive of the business: page by page, one file after the other,
// and what fails is named and stops nothing.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_arrived_einvoices_seed.dart';
import 'package:deskilo/features/money/application/einvoice_arrivals.dart';
import 'package:deskilo/features/money/application/einvoice_originals.dart';
import 'package:deskilo/features/money/data/supabase_einvoice_inbox_repository.dart';
import 'package:deskilo/features/money/data/supabase_purchase_repository.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

/// A PDF original with the id [id].
EInvoiceOriginal _pdf(String id) =>
    EInvoiceOriginal(table: EInvoiceOriginal.deliveries, id: id, kind: DeliveryFileKind.pdf);

/// A server that lists [originals] and fails where it is told to.
class _Server implements EInvoiceOriginalsRepository {
  _Server(this.originals);

  final List<EInvoiceOriginal> originals;

  /// What the reading of a file, or of the page after it, ends with.
  final Map<String, Exception> fails = {};
  Exception? listFails;

  /// Whether the server hands out the first page again and again.
  bool repeats = false;
  final List<String?> pagesAfter = [];
  int _reading = 0;

  /// How many files were read at the same moment, at the most.
  int atOnce = 0;

  @override
  Future<List<EInvoiceOriginal>> fetchOriginals(String workspaceId, {EInvoiceOriginal? after, required int limit}) async {
    pagesAfter.add(after?.id);
    if (listFails case final failed? when after != null || originals.isEmpty) throw failed;
    final from = after == null || repeats ? 0 : originals.indexWhere((o) => o.id == after.id) + 1;
    return originals.skip(from).take(limit).toList();
  }

  @override
  Future<Uint8List?> fetchOriginalBytes(EInvoiceOriginal original) async {
    _reading++;
    if (_reading > atOnce) atOnce = _reading;
    await Future<void>.delayed(Duration.zero);
    _reading--;
    if (fails[original.id] case final failed?) throw failed;
    return original.id == 'empty' ? null : utf8.encode(original.id);
  }
}

void main() {
  /// The names of what was read, and what is missing.
  List<Object> namesOf(ReceivedOriginals read) => [
    [for (final f in read.files) f.name],
    {for (final m in read.missing) m.name: m.reason},
  ];

  test('two pages are read to the end, one file at a time', () async {
    final server = _Server([for (final id in ['a', 'b', 'c', 'd', 'e']) _pdf(id)]);
    final read = await EInvoiceOriginals(server, pageSize: 3).readAll('ws');
    expect(namesOf(read), [[for (final id in ['a', 'b', 'c', 'd', 'e']) 'einvoice_deliveries-$id.pdf'], isEmpty]);
    expect(server.pagesAfter, [null, 'c']);
    expect(server.atOnce, 1);
  });

  test('a file that fails in the middle is named with its reason, and the rest is there', () async {
    final server = _Server([for (final id in ['a', 'gone', 'lost', 'empty', 'z']) _pdf(id)])
      ..fails.addAll({
        'gone': const PostgrestException(message: 'unknown document', code: DkCode.dkn01),
        'lost': Exception('the connection dropped'),
      });
    expect(namesOf(await EInvoiceOriginals(server).readAll('ws')), [
      ['einvoice_deliveries-a.pdf', 'einvoice_deliveries-z.pdf'],
      {
        'einvoice_deliveries-gone.pdf': MissingOriginal.gone,
        'einvoice_deliveries-lost.pdf': MissingOriginal.notRead,
        'einvoice_deliveries-empty.pdf': MissingOriginal.empty,
      },
    ]);
  });

  test('a list that breaks off keeps what it named, and says so', () async {
    final server = _Server([_pdf('a'), _pdf('b'), _pdf('c')])..listFails = Exception('the connection dropped');
    expect(namesOf(await EInvoiceOriginals(server, pageSize: 2).readAll('ws')), [
      ['einvoice_deliveries-a.pdf', 'einvoice_deliveries-b.pdf'],
      {'': MissingOriginal.listNotRead},
    ]);
  });

  test('a list that begins again and again is no endless reading', () async {
    final server = _Server([_pdf('a'), _pdf('b')])..repeats = true;
    final read = await EInvoiceOriginals(server, pageSize: 2).readAll('ws');
    expect(read.files, hasLength(2));
    expect(read.missing.single.reason, MissingOriginal.listNotRead);
  });

  test('a server without the functions is told apart from a failure', () async {
    final server = _Server(const [])
      ..listFails = const PostgrestException(message: 'not found', code: PgCode.pgrstFunctionNotFound);
    expect(namesOf(await EInvoiceOriginals(server).readAll('ws')), [isEmpty, {'': MissingOriginal.notYet}]);
  });

  test('no received invoice: no file, and nothing is missing', () async {
    expect(namesOf(await EInvoiceOriginals(_Server(const [])).readAll('ws')), [isEmpty, isEmpty]);
  });

  test('a name holds nothing that could be a path', () {
    const strange = EInvoiceOriginal(table: '../x', id: 'a/../b', kind: DeliveryFileKind.other);
    expect(strange.fileName, 'x-ab.bin');
  });

  test('what is asked of the server, and each file by the function of its table', () async {
    final sent = <(String, Object?)>[];
    final client = SupabaseClient(
      'https://backend.example.test',
      'key',
      httpClient: MockClient((request) async {
        final function = request.url.pathSegments.last;
        sent.add((function, jsonDecode(request.body)));
        final answer = switch (function) {
          'einvoice_originals_v1' =>
            '[{"record_table":"einvoice_deliveries","record_id":"d1","kind":null},'
                '{"record_table":"einvoice_inbox","record_id":"i1","kind":"xml"}]',
          'einvoice_delivery_file_v1' => '{"file_name":"../a","file_type":null,"content_base64":"AAEA","source_xml":null}',
          _ => '{"kind":"xml","syntax":"ubl","source_xml":"<I>Dupré</I>"}',
        };
        return http.Response.bytes(utf8.encode(answer), 200, headers: {'content-type': 'application/json; charset=utf-8'}, request: request);
      }),
    );
    addTearDown(client.dispose);
    final read = await EInvoiceOriginals(
      SupabaseEInvoiceInboxRepository(client, SupabasePurchaseRepository(client)),
    ).readAll('ws');
    expect({for (final f in read.files) f.name: f.bytes}, {
      'einvoice_deliveries-d1.bin': [0, 1, 0],
      'einvoice_inbox-i1.xml': utf8.encode('<I>Dupré</I>'),
    });
    expect(sent.map((s) => s.$1), ['einvoice_originals_v1', 'einvoice_delivery_file_v1', 'einvoice_inbox_file_v1']);
    expect(sent.first.$2, {'p_workspace_id': 'ws', 'p_after_table': null, 'p_after_id': null, 'p_limit': 500});
    expect(sent.last.$2, {'p_inbox_id': 'i1'});
  });

  test('the Demo holds the originals of its arrived invoices, page by page too', () async {
    final inbox = FakeEInvoiceInboxRepository()..ownNumbers = () => (vatId: '', legalId: '12345678900011');
    seedDemoArrivedEInvoices(inbox, DateTime.utc(2026, 12, 20), legalId: '12345678900011');
    await EInvoiceArrivals(inbox).fileWaiting('ws', goOn: () => true);
    final read = await EInvoiceOriginals(inbox, pageSize: 2).readAll('ws');
    final names = [for (final f in read.files) f.name];
    expect(names.take(2), ['einvoice_deliveries-demo-delivery-energy.xml', 'einvoice_deliveries-demo-delivery-other.xml']);
    expect(names.skip(2).single, startsWith('einvoice_inbox-'));
    expect(read.missing, isEmpty);
    expect(read.files.first.bytes, inbox.deliveries.first.bytes);
  });
}
