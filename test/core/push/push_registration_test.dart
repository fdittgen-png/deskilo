// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person who leaves waits a few seconds at most for a server that does not answer, whether they sign out or end the
// connection to it. A server that could not be told holds an address that reaches nobody: the device takes another one.
import 'dart:async';

import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/net/net_timeouts.dart';
import 'package:deskilo/core/push/push_address_store.dart';
import 'package:deskilo/core/push/push_registration.dart';
import 'package:flutter_test/flutter_test.dart';


/// A server that takes every request and never answers one.
PushServer _silent(String source) => PushServer(
  source: source,
  account: 'account',
  register: (_) => Completer<bool>().future,
  remove: (_) => Completer<void>().future,
);

/// A server that answers at once and keeps what it is told in [held].
PushServer _answering(String source, Set<String> held) => PushServer(
  source: source,
  account: 'account',
  register: (endpoint) async {
    held.add(endpoint);
    return true;
  },
  remove: (endpoint) async => held.remove(endpoint),
);

void main() {
  test('a list that cannot be read counts as not taken off', () async {
    final home = <String>{};
    var unread = false, renewed = 0;
    final registration = PushRegistration(
      () async => [_answering('', home), if (unread) PushServer.unread(StateError('no list'), StackTrace.empty) else _silent('far')],
      renewAddress: () async => renewed++,
      store: InMemoryPushAddressStore(),
    );
    unread = true;
    await registration.endpointIs('fcm:first');
    expect(home, {'fcm:first'});
    await registration.signingOut();
    expect([home, renewed], [<String>{}, 1]);
    await registration.signedIn();
    await registration.endpointIs('fcm:second');
    await registration.leave('far', () async {});
    await pumpEventQueue();
    expect(renewed, 2);
  });

  testWidgets('signing out goes on although a server stays silent, and the device gives up its address', (tester) async {
    var renewed = 0;
    final registration = PushRegistration(() async => [_silent(''), _silent('far')], renewAddress: () async => renewed++, store: InMemoryPushAddressStore());
    unawaited(registration.endpointIs('fcm:first'));
    await tester.pump();
    var left = false;
    unawaited(registration.signingOut().then((_) => left = true));
    await tester.pump(NetTimeouts.leaving - const Duration(milliseconds: 1));
    expect((left, renewed), (false, 0));
    await tester.pump(const Duration(milliseconds: 1));
    expect((left, renewed), (true, 1));
    // what was asked before ends by itself
    await tester.pump(NetTimeouts.request * 2);
    expect(renewed, 1);
  });

  testWidgets('a connection ends although its server stays silent, and the others get the new address', (tester) async {
    final home = <String>{};
    var connected = true;
    late final PushRegistration registration;
    registration = PushRegistration(
      () async => [_answering('', home), if (connected) _silent('far')],
      renewAddress: () async => unawaited(registration.endpointIs('fcm:second')),
      store: InMemoryPushAddressStore(),
    );
    unawaited(registration.endpointIs('fcm:first'));
    await tester.pump(NetTimeouts.request);
    expect(home, {'fcm:first'});
    unawaited(registration.leave('far', () async => connected = false));
    await tester.pump(NetTimeouts.leaving - const Duration(milliseconds: 1));
    expect(connected, isTrue);
    await tester.pump(const Duration(milliseconds: 1));
    expect(connected, isFalse);
    await tester.pump();
    expect(home, {'fcm:second'});
  });

  test('the address stays when every server took the device off', () async {
    final home = <String>{}, far = <String>{};
    var renewed = 0;
    final registration = PushRegistration(
      () async => [_answering('', home), _answering('far', far)],
      renewAddress: () async => renewed++,
      store: InMemoryPushAddressStore(),
    );
    await registration.endpointIs('fcm:first');
    await registration.signingOut();
    expect([home, far, renewed], [<String>{}, <String>{}, 0]);
    await registration.signedIn();
    expect([home, far, renewed], [{'fcm:first'}, {'fcm:first'}, 0]);
  });

  test('an address that could not be given up is given up before the next person is registered', () async {
    final home = <String>{};
    var offline = false, renewed = 0;
    late final PushRegistration registration;
    registration = PushRegistration(
      () async => [
        PushServer(
          source: '',
          account: 'account',
          register: (endpoint) async {
            home.add(endpoint);
            return true;
          },
          remove: (endpoint) async => offline ? throw StateError('offline') : home.remove(endpoint),
        ),
      ],
      renewAddress: () async {
        if (offline) throw StateError('offline');
        renewed++;
        unawaited(registration.endpointIs('fcm:second'));
      },
      store: InMemoryPushAddressStore(),
    );
    await registration.endpointIs('fcm:first');
    offline = true;
    await registration.signingOut();
    await pumpEventQueue();
    expect([home, renewed], [{'fcm:first'}, 0]);
    offline = false;
    home.clear(); // the row of the person before is theirs; what counts is what the next one gets
    await registration.signedIn();
    await pumpEventQueue();
    expect([home, renewed], [{'fcm:second'}, 1]);
  });

  testWidgets('the app ends while a server owes its answer: the next start gives up the address first', (tester) async {
    final store = InMemoryPushAddressStore();
    final before = PushRegistration(() async => [_silent('')], renewAddress: () async {}, store: store);
    unawaited(before.endpointIs('fcm:first'));
    await tester.pump();
    unawaited(before.signingOut());
    await tester.pump();
    expect(store.address, PushAddress.giveUp);

    // the next run: the transport still names the old address, and giving it up fails at first
    final home = <String>[];
    var offline = true;
    late final PushRegistration next;
    next = PushRegistration(
      () async => [
        PushServer(
          source: '',
          account: 'next',
          register: (endpoint) async {
            home.add(endpoint);
            return true;
          },
          remove: (_) async {},
        ),
      ],
      renewAddress: () async {
        if (offline) throw StateError('offline');
        unawaited(next.endpointIs('fcm:second'));
      },
      store: store,
    );
    await next.endpointIs('fcm:first');
    expect([home, store.address], [<String>[], PushAddress.giveUp]);
    offline = false;
    await next.signedIn();
    await tester.pump();
    expect([home.toSet(), store.address], [{'fcm:second'}, PushAddress.held]);
    await tester.pump(NetTimeouts.request * 2);
  });

  test('signing out before the address arrived gives up the one of the run before, and none where there was none', () async {
    for (final kept in PushAddress.values) {
      var renewed = 0;
      final store = InMemoryPushAddressStore()..address = kept;
      final registration = PushRegistration(
        () async => [_answering('', <String>{})],
        renewAddress: () async => renewed++,
        store: store,
      );
      await registration.signingOut();
      await pumpEventQueue();
      expect((renewed, store.address), (kept == PushAddress.free ? 0 : 1, PushAddress.free), reason: kept.name);
    }
  });

  test('an address left behind is given up although this device registers nowhere', () async {
    var renewed = 0;
    final store = InMemoryPushAddressStore()..address = PushAddress.giveUp;
    final registration = PushRegistration(() async => [], renewAddress: () async => renewed++, store: store);
    await registration.serversChanged();
    expect((renewed, store.address), (1, PushAddress.free));
    await registration.serversChanged();
    expect(renewed, 1);
  });

  test('a sign-out every server heard of does not end what an earlier connection left to do', () async {
    final store = InMemoryPushAddressStore();
    var connected = true;
    final registration = PushRegistration(
      () async => [
        _answering('', <String>{}),
        if (connected)
          PushServer(
            source: 'far',
            account: 'account',
            register: (_) async => true,
            remove: (_) async => throw StateError('offline'),
          ),
      ],
      renewAddress: () async => throw StateError('offline'),
      store: store,
    );
    await registration.endpointIs('fcm:first');
    await registration.leave('far', () async => connected = false);
    await pumpEventQueue();
    await registration.signingOut();
    await pumpEventQueue();
    expect(store.address, PushAddress.giveUp);
  });

  testWidgets('a person leaves although the storage of the device stays silent', (tester) async {
    var renewed = 0;
    final registration = PushRegistration(() async => [], renewAddress: () async => renewed++, store: _SilentStore());
    var left = false;
    unawaited(registration.signingOut().then((_) => left = true));
    await tester.pump(NetTimeouts.leaving - const Duration(milliseconds: 1));
    expect(left, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect((left, renewed), (true, 1));
  });

  test('a store that cannot be read counts as an address to give up', () async {
    var renewed = 0;
    final registration = PushRegistration(
      () async => [_answering('', <String>{})],
      renewAddress: () async => renewed++,
      store: _BrokenStore(),
    );
    await registration.endpointIs('fcm:first');
    expect(renewed, 1);
  });
}

/// A device storage that takes every question and never answers one.
class _SilentStore implements PushAddressStore {
  @override
  Future<PushAddress> read() => Completer<PushAddress>().future;

  @override
  Future<void> write(PushAddress address) => Completer<void>().future;
}

/// A device storage that refuses every question.
class _BrokenStore implements PushAddressStore {
  @override
  Future<PushAddress> read() async => throw StateError('no storage');

  @override
  Future<void> write(PushAddress address) async => throw StateError('no storage');
}
