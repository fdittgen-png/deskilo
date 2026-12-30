// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No call that may write leaves for a test business whose date is not known; a real business never waits and says nothing.
import 'package:deskilo/core/backend/business_date_gate.dart';
import 'package:deskilo/core/backend/own_writes.dart';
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

  test('a call without the header, as every one of a real business, never waits', () {
    expect(businessDateGate.hold('POST', at('create_invoice'), {}), isNull);
    expect(businessDateGate.hold('POST', at('create_invoice'), {clockHeader: 'a:3'}), isNull);
  });
}
