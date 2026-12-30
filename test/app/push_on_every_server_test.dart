// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This device is registered at every server the person belongs to, with the members that server itself names, and is taken
// off there again when the connection ends, the person signs out or turns push off.
import 'package:deskilo/core/backend/connected_installation_providers.dart';
import 'package:deskilo/core/push/push_providers.dart';
import 'package:deskilo/core/push/push_service.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/two_servers.dart';

/// The app as it runs: the push service started, and everything it asked forgotten.
Future<(TwoServers, PushService?)> _running({
  List<String> connected = const ['one', 'two'],
  void Function(List<PlayedServer>)? before,
}) async {
  final s = await TwoServers.start(connected: connected, before: before);
  s.container.listen(pushBootstrapProvider, (_, _) {});
  final service = await s.container.read(pushBootstrapProvider.future);
  await s.settle();
  return (s, service);
}

/// Which device address each server holds, and for which member.
Map<String, Set<(String, String)>> _held(TwoServers s) => {for (final server in s.all) server.name: server.endpoints};

/// The requests to the registry of all servers.
List<Asked> _registry(TwoServers s) => [for (final server in s.all) ...server.of('push_endpoints')];

void main() {
  test('every server gets the device for its own member only', () async {
    final (s, _) = await _running();
    expect(_held(s), {
      for (final server in s.all) server.name: {(server.member, 'fcm:first')},
    });
    for (final server in s.all) {
      final others = [for (final other in s.all) if (other != server) ...[other.member, other.origin, other.endpoint.key]];
      for (final asked in server.asked) {
        for (final foreign in others) {
          expect('${asked.query} ${asked.body}', isNot(contains(foreign)));
        }
      }
    }
  });

  test('opening a business on another server registers nothing anew', () async {
    final (s, _) = await _running();
    s.forget();
    await s.open(s.one);
    await s.container.read(pushBootstrapProvider.future);
    await s.settle();
    await s.open(s.two);
    await s.settle();
    expect(_registry(s), isEmpty);
  });

  test('a business without push gets no device, the others do', () async {
    final (s, _) = await _running(before: (all) => all[1].pushOn = false);
    expect(s.root.endpoints, hasLength(1));
    expect(s.one.endpoints, isEmpty);
    expect(s.two.endpoints, hasLength(1));
  });

  test('push off in the own business leaves the other servers theirs', () async {
    final (s, _) = await _running(before: (all) => all.first.pushOn = false);
    expect(s.root.endpoints, isEmpty);
    expect(s.one.endpoints, {(s.one.member, 'fcm:first')});
  });

  test('a new address replaces the old one on every server', () async {
    final (s, _) = await _running();
    s.push.renew('fcm:second');
    await s.settle();
    expect(_held(s), {
      for (final server in s.all) server.name: {(server.member, 'fcm:second')},
    });
  });

  test('a server connected later is added, the others are not asked again', () async {
    final (s, _) = await _running(connected: ['one']);
    expect(s.two.endpoints, isEmpty);
    s.forget();
    await s.pool.connect(s.two.endpoint, 'user@example.test', 'password');
    s.container.invalidate(connectedSourcesProvider);
    await s.settle();
    expect(s.two.endpoints, {(s.two.member, 'fcm:first')});
    expect(s.root.of('push_endpoints'), isEmpty);
    expect(s.one.of('push_endpoints'), isEmpty);
  });

  test('a disconnected server holds nothing of the device any more, and gets nothing later', () async {
    final (s, _) = await _running();
    await s.container.read(pushRegistrationProvider).leave(s.one.origin, () => s.pool.disconnect(s.one.origin));
    s.container.invalidate(connectedSourcesProvider);
    await s.settle();
    expect(s.one.endpoints, isEmpty);
    expect([for (final c in await s.pool.list()) c.endpoint.url], [s.two.origin]);
    s
      ..forget()
      ..push.renew('fcm:second');
    await s.settle();
    expect(s.one.asked, isEmpty);
    expect(s.two.endpoints, {(s.two.member, 'fcm:second')});
  });

  test('a connection ends also when its server does not answer', () async {
    final (s, _) = await _running();
    s.one.down = true;
    await s.container.read(pushRegistrationProvider).leave(s.one.origin, () => s.pool.disconnect(s.one.origin));
    expect([for (final c in await s.pool.list()) c.endpoint.url], [s.two.origin]);
    // the address that server still holds is given up, and the others get the next one
    await s.settle();
    expect(s.two.endpoints, contains((s.two.member, 'fcm:first again')));
    expect(s.root.endpoints, contains((s.root.member, 'fcm:first again')));
  });

  test('a server that does not answer stops none of the others and is asked again', () async {
    final (s, _) = await _running(before: (all) => all[1].down = false);
    s.one
      ..endpoints.clear()
      ..down = true;
    // heard, not cleared: the shared log may still owe a write to an earlier test of this process
    final heard = <TraceEntry>[];
    final hearing = TraceLogger.instance.added.listen(heard.add);
    addTearDown(hearing.cancel);
    s.push.renew('fcm:second');
    await s.settle();
    expect(s.root.endpoints, {(s.root.member, 'fcm:second')});
    expect(s.two.endpoints, {(s.two.member, 'fcm:second')});
    final written = heard.where((e) => e.area == 'push').map((e) => '${e.message} ${e.error}').join(' ');
    expect(written, contains('push endpoint save failed'));
    for (final secret in [s.one.origin, 'one.example', s.one.endpoint.key, s.one.member, s.one.account, 'fcm:']) {
      expect(written, isNot(contains(secret)));
    }
    s.one.down = false;
    s.container.invalidate(connectedSourcesProvider);
    await s.settle();
    expect(s.one.endpoints, {(s.one.member, 'fcm:second')});
  });

  test('signing out takes the device off everywhere, and the next sign-in brings it back', () async {
    final (s, _) = await _running();
    await s.container.read(pushRegistrationProvider).signingOut();
    expect(_held(s).values, everyElement(isEmpty));
    s
      ..forget()
      ..push.renew('fcm:second');
    await s.settle();
    expect(_held(s).values, everyElement(isEmpty), reason: 'nobody is registered while the person leaves');
    s.signIn(null);
    await s.settle();
    s.signIn(s.root.account);
    await s.settle();
    expect(s.root.endpoints, {(s.root.member, 'fcm:second')});
  });

  test('push off on this device takes it off everywhere', () async {
    final (s, service) = await _running();
    await service!.optOut();
    expect(_held(s).values, everyElement(isEmpty));
  });

  test('nothing changes with one server: one registration, for all members there', () async {
    final (s, _) = await _running(connected: []);
    final asked = s.root.of('push_endpoints');
    expect(asked, hasLength(1));
    expect(asked.single.method, 'POST');
    expect(asked.single.body, '[{"member_id":"root-member","endpoint":"fcm:first"}]');
    expect(s.root.of('members'), hasLength(1));
    expect([...s.one.asked, ...s.two.asked], isEmpty);
  });

  test('nothing changes with one server that has push off: no service and no registration', () async {
    final (s, service) = await _running(connected: [], before: (all) => all.first.pushOn = false);
    expect(service, isNull);
    expect(_registry(s), isEmpty);
  });
}
