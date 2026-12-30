// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where this device is registered for push. A person belongs to businesses on several servers, and each server sends its own
// notifications: the device's address is kept at every one of them, and is taken off again where the person leaves. What a
// server is asked, and with which members, is the server's own affair (see push_providers); this file holds the order.
import 'dart:async';

import '../net/net_timeouts.dart';
import '../trace/trace_logger.dart';

/// One server the person has an account on, as this device registers there.
class PushServer {
  const PushServer({required this.source, required this.account, required this.register, required this.remove});

  /// The server's address, '' for the one the app is signed in to. Never written to the trace.
  final String source;

  /// The person's account there: another one on the same server is registered anew.
  final String account;

  /// Saves the device's address for the person's own members on this server; false when there is no member to save it for.
  final Future<bool> Function(String endpoint) register;

  /// Forgets the device's address on this server.
  final Future<void> Function(String endpoint) remove;
}

/// Keeps the address of this device at every server of the person.
///
/// Each server is asked on its own: one that does not answer stops none of the others, and is asked again with the next
/// start, the next address of the device or the next change of the servers. What is asked of ONE server runs one after the
/// other, so a take-off never overtakes the registration it is meant to undo.
class PushRegistration {
  PushRegistration(this._servers);

  /// The servers of the person as they are now, the own one first.
  final Future<List<PushServer>> Function() _servers;

  String? _endpoint;

  /// Whether the person is leaving: nothing is registered until somebody is signed in again.
  bool _leaving = false;

  /// What was saved in this run: server to the account and the address saved for it.
  final _held = <String, (String account, String endpoint)>{};
  final _turns = <String, Future<void>>{};

  /// The transport gave the device the address [endpoint]: every server gets it, and forgets the one of before.
  Future<void> endpointIs(String endpoint) async {
    final before = _endpoint == endpoint ? null : _endpoint;
    _endpoint = endpoint;
    await _each((server) async {
      await _register(server, endpoint, again: server.source.isEmpty);
      if (before != null) await _ask(server, 'push endpoint removal failed', () => server.remove(before));
    });
  }

  /// A server was connected, or push was switched on in a business: whoever does not hold the device yet gets it.
  Future<void> serversChanged() async {
    final endpoint = _endpoint;
    if (endpoint == null) return;
    await _each((server) => _register(server, endpoint));
  }

  /// Somebody is signed in: the servers are those of this account from now on.
  Future<void> signedIn() {
    _leaving = false;
    return serversChanged();
  }

  /// Takes the device off the server [source] and then ends the connection with [disconnect], while its session still
  /// stands. The connection ends also when that server does not answer.
  Future<void> leave(String source, Future<void> Function() disconnect) => _inTurn(source, () async {
    final endpoint = _endpoint;
    if (endpoint != null) {
      for (final server in await _known()) {
        if (server.source != source) continue;
        await _ask(server, 'push endpoint removal failed', () => server.remove(endpoint), limit: NetTimeouts.leaving);
      }
    }
    _held.remove(source);
    var ended = false;
    try {
      await disconnect();
      ended = true;
    } finally {
      // the connection still stands, so the device goes back on it
      if (!ended) unawaited(serversChanged());
    }
  });

  /// Takes the device off every server while the sessions still stand. The device keeps its address: whoever signs in next
  /// is registered with it. The person leaves also when a server does not answer in time.
  Future<void> signingOut() async {
    _leaving = true;
    try {
      // one limit for all of it: a server may still owe the answer to what was asked before
      await _takeOffEverywhere(_endpoint).timeout(NetTimeouts.leaving);
    } on TimeoutException catch (e, st) {
      TraceLogger.instance.warn('push', 'a server did not answer before the sign-out', error: e.runtimeType, stackTrace: st);
    }
  }

  /// Takes the device off every server and forgets its address: push is off on this device.
  Future<void> forget() async {
    final endpoint = _endpoint;
    _endpoint = null;
    await _takeOffEverywhere(endpoint);
  }

  /// Asks every server to forget [endpoint]; nothing is asked of a device that never had one.
  Future<void> _takeOffEverywhere(String? endpoint) async {
    if (endpoint == null) return;
    await _each((server) async {
      _held.remove(server.source);
      await _ask(server, 'push endpoint removal failed', () => server.remove(endpoint));
    });
  }

  /// Saves [endpoint] at [server] unless it already holds it for this account; [again] saves it all the same.
  Future<void> _register(PushServer server, String endpoint, {bool again = false}) async {
    if (_leaving || endpoint != _endpoint) return;
    if (!again && _held[server.source] == (server.account, endpoint)) return;
    await _ask(server, 'push endpoint save failed', () async {
      if (await server.register(endpoint)) _held[server.source] = (server.account, endpoint);
    });
  }

  /// Runs [ask] for every server, each in its own turn.
  Future<void> _each(Future<void> Function(PushServer server) ask) async {
    final servers = await _known();
    await Future.wait([for (final server in servers) _inTurn(server.source, () => ask(server))]);
  }

  /// The servers, or none when even the list cannot be read.
  Future<List<PushServer>> _known() async {
    try {
      return await _servers();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('push', 'the servers of this device were not read', error: e.runtimeType, stackTrace: st);
      return const [];
    }
  }

  /// Runs [task] once everything asked of [source] before has ended.
  Future<void> _inTurn(String source, Future<void> Function() task) async {
    final before = _turns[source];
    final over = Completer<void>();
    _turns[source] = over.future;
    try {
      await before;
      await task();
    } finally {
      // also after a failure, which whoever asked receives: the next one has its turn
      over.complete();
    }
  }

  /// One question to one server, given up after [limit]. A failure is written down by its kind alone: neither the server nor the device nor a member
  /// is named.
  Future<void> _ask(
    PushServer server,
    String failed,
    Future<void> Function() question, {
    Duration limit = NetTimeouts.request,
  }) async {
    try {
      await question().timeout(limit);
    } on Object catch (e, st) {
      TraceLogger.instance.error('push', failed, error: e.runtimeType, stackTrace: st);
    }
  }
}
