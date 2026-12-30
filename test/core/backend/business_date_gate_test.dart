// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No call that may write leaves for a test business whose date is not known; a real business never waits and says nothing.
import 'package:deskilo/core/backend/business_date_gate.dart';
import 'package:deskilo/core/backend/own_writes.dart';
import 'package:deskilo/core/time/clock_doubt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final sent = <http.BaseRequest>[];
  setUp(sent.clear);
  final client = OwnWritesClient(MockClient((request) async {
    sent.add(request);
    return http.Response('{}', 200);
  }));
  Uri at(String name) => Uri.parse('https://host.example/rest/v1/rpc/$name');
  Map<String, String> unknown(String id) => {clockHeader: BusinessDateGate.unknownHeader(id)};

  test('a write waits for the date and leaves with it; the question for the date and a plain read go at once', () async {
    businessDateGate.ask('a');
    final write = client.post(at('create_invoice'), headers: unknown('a'));
    await client.post(at('workspace_clock_v1'), headers: unknown('a'));
    await client.get(at('members'), headers: unknown('a'));
    expect([for (final r in sent) r.url.pathSegments.last], ['workspace_clock_v1', 'members']);
    expect(sent.every((r) => !r.headers.containsKey(clockHeader)), isTrue);
    businessDateGate.known('a', 4);
    await write;
    expect(sent.last.headers[clockHeader], 'a:4');
  });

  test('a business that never had a date, or a server that knows none, gets the call without the header', () async {
    businessDateGate.ask('b');
    final write = client.post(at('create_invoice'), headers: unknown('b'));
    businessDateGate.known('b', 0);
    await write;
    expect(sent.single.headers.containsKey(clockHeader), isFalse);
  });

  test('a date that cannot be read stops the write, and after another try it leaves', () async {
    businessDateGate.unreadable('c');
    await expectLater(client.post(at('create_invoice'), headers: unknown('c')), throwsA(isA<BusinessDateUnknown>()));
    expect(sent, isEmpty);
    businessDateGate.ask('c');
    final again = client.post(at('create_invoice'), headers: unknown('c'));
    businessDateGate.known('c', 2);
    await again;
    expect(sent.single.headers[clockHeader], 'c:2');
  });

  group('a call for another business than the selected one', () {
    final asked = <String>[];
    final dates = <String, Future<int> Function()>{};
    /// The test businesses t1 (its date is change 7) and t2 (never had one); down cannot be read.
    setUp(() {
      asked.clear();
      dates
        ..clear()
        ..addAll({'t1': () async => 7, 't2': () async => 0, 'down': () async => throw StateError('no line')});
      businessDateGate.know(dates.keys.toSet(), (id) {
        asked.add(id);
        return dates[id]!();
      });
    });
    tearDown(() => businessDateGate.know(const {}, null));
    const selected = {clockHeader: 'chosen:3'};

    test('says the date of its own, by the words of the call, of a row, of its address or of its page', () async {
      await client.post(at('book_session_once'), headers: selected, body: '{"p_workspace_id":"t1"}');
      await client.post(Uri.parse('https://host.example/rest/v1/notes'), headers: selected, body: '[{"workspace_id":"t1"}]');
      await client.patch(Uri.parse('https://host.example/rest/v1/notes?workspace_id=eq.t1'), headers: selected, body: '{"a":1}');
      await callsOfBusiness('t1', () => client.post(at('cancel_reservation'), headers: selected, body: '{"p_reservation_id":"r"}'));
      expect([for (final r in sent) r.headers[clockHeader]], ['t1:7', 't1:7', 't1:7', 't1:7']);
    });

    test('says none for a real business, and for a test business that never had a date', () async {
      await client.post(at('book_session_once'), headers: selected, body: '{"p_workspace_id":"real"}');
      await client.post(at('book_session_once'), headers: selected, body: '{"p_workspace_id":"t2"}');
      expect(sent.any((r) => r.headers.containsKey(clockHeader)), isFalse);
      expect(asked, ['t2']);
    });

    test('is not sent while its date cannot be read, and leaves after the next try', () async {
      Future<void> book() => client.post(at('book_session_once'), headers: selected, body: '{"p_workspace_id":"down"}');
      await expectLater(book(), throwsA(isA<BusinessDateUnknown>()));
      expect(sent, isEmpty);
      dates['down'] = () async => 2;
      await book();
      expect(sent.single.headers[clockHeader], 'down:2');
    });

    test('of the selected business, a plain read and a function of the server stay as they are', () async {
      await client.post(at('create_invoice'), headers: selected, body: '{"p_workspace_id":"chosen"}');
      await client.post(at('cancel_reservation'), headers: selected, body: '{"p_reservation_id":"r"}');
      await client.get(at('members?workspace_id=eq.t1'), headers: selected);
      await client.post(Uri.parse('https://host.example/functions/v1/pay'), body: '{"workspace_id":"t1"}');
      expect([for (final r in sent) r.headers[clockHeader]], ['chosen:3', 'chosen:3', 'chosen:3', null]);
      expect(asked, isEmpty);
    });
  });

  test('a call refused for an old date has the date read again; one without a date does not', () async {
    final refusing = OwnWritesClient(MockClient((_) async => http.Response('{"code":"DKT03"}', 409)));
    final before = clockDoubts.value;
    await refusing.post(at('create_invoice'));
    expect(clockDoubts.value, before);
    await refusing.post(at('create_invoice'), headers: {clockHeader: 'a:3'});
    expect(clockDoubts.value, before + 1);
  });

  test('a call without the header, as every one of a real business, never waits', () {
    expect(businessDateGate.hold('POST', at('create_invoice'), {}), isNull);
    expect(businessDateGate.hold('POST', at('create_invoice'), {clockHeader: 'a:3'}), isNull);
  });
}
