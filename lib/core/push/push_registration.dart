// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where this device is registered for push. A person belongs to businesses on several servers, and each server sends its own
// notifications: the device's address is kept at every one of them, and is taken off again where the person leaves. What a
// server is asked, and with which members, is the server's own affair (see push_providers); this file holds the order.
import 'dart:async';

import '../net/net_timeouts.dart';
import '../trace/trace_logger.dart';
import 'push_address_store.dart';

/// One server the person has an account on, as this device registers there.
class PushServer {
  const PushServer({required this.source, required this.account, required this.register, required this.remove});

  /// Stands for the servers a list that failed with [error] does not name: nothing is registered there, and a take-off fails
  /// with the same error, because nobody knows which server still holds the address.
  PushServer.unread(Object error, StackTrace stack)
    : this(source: '?', account: '', register: (_) async => false, remove: (_) => Future.error(error, stack));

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
  PushRegistration(this._servers, {required this._renewAddress, required this._store});

  /// The servers of the person as they are now, the own one first, with a [PushServer.unread] when some may be missing.
  final Future<List<PushServer>> Function() _servers;

  /// Gives up the device's address for another one: what a server still sends to the old one arrives nowhere.
  final Future<void> Function() _renewAddress;

  /// Keeps over a restart where the address stands.
  final PushAddressStore _store;

  /// Whether a server may still hold the address for somebody who left. Nothing is registered until it is given up.
  bool _stale = false;

  /// Whether a server may hold the address, also from a run of the app before this one.
  bool _registered = false;

  /// How many take-offs wait for their answer. The app may end before it comes, so the store counts them as not done.
  int _untold = 0;

  /// What the app before this start left to do, read once.
  late final Future<void> _remembered = _recall();

  /// The attempt to give up the address that is under way.
  Future<void>? _givingUp;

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
    if (!await _addressIsFree()) return;
    await _each((server) async {
      await _register(server, endpoint, again: server.source.isEmpty);
      if (before != null && !_leaving) await _ask(server, 'push endpoint removal failed', () => server.remove(before));
    });
  }

  /// A server was connected, or push was switched on in a business: whoever does not hold the device yet gets it.
  Future<void> serversChanged() async {
    if (!await _addressIsFree()) return;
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
  /// stands. The connection ends also when that server does not answer; then the device takes another address.
  Future<void> leave(String source, Future<void> Function() disconnect) => _inTurn(source, () async {
    final endpoint = _endpoint;
    await _asking();
    // an address this run does not know yet may still stand from the one before
    var takenOff = endpoint == null && !_registered;
    if (endpoint != null) {
      final (:servers, complete: _) = await _known();
      for (final server in servers) {
        if (server.source != source) continue;
        takenOff = await _ask(server, 'push endpoint removal failed', () => server.remove(endpoint), limit: NetTimeouts.leaving);
      }
    }
    _held.remove(source);
    var ended = false;
    try {
      await disconnect();
      ended = true;
    } finally {
      // the connection still stands, so the device goes back on it
      unawaited(_answered(takenOff: takenOff || !ended));
      if (!ended) unawaited(serversChanged());
    }
  });

  /// Takes the device off every server while the sessions still stand. The device keeps its address: whoever signs in next
  /// is registered with it. The person leaves also when a server does not answer in time; then the device takes another
  /// address.
  Future<void> signingOut() async {
    _leaving = true;
    final endpoint = _endpoint;
    await _asking();
    // an address this run does not know yet may still stand from the one before
    var takenOff = endpoint == null && !_registered;
    try {
      // one limit for all of it: a server may still owe the answer to what was asked before
      if (endpoint != null) takenOff = await _takeOffEverywhere(endpoint).timeout(NetTimeouts.leaving);
    } on TimeoutException catch (e, st) {
      TraceLogger.instance.warn('push', 'a server did not answer before the sign-out', error: e.runtimeType, stackTrace: st);
    }
    if (takenOff) _registered = false;
    unawaited(_answered(takenOff: takenOff));
  }

  /// A take-off begins: until its answer is there, a restart gives up the address. A storage that does not answer holds
  /// nobody up, and counts as one that names an address.
  Future<void> _asking() async {
    _untold++;
    await _remembered.then((_) => _remember()).timeout(NetTimeouts.leaving, onTimeout: () => _registered = true);
  }

  /// A take-off ended. A server that could not be told holds an address the device gives up, and nobody waits for that.
  Future<void> _answered({required bool takenOff}) async {
    _untold--;
    if (!takenOff) _stale = true;
    final kept = _remember();
    if (_stale) unawaited(_giveUpAddress());
    await kept;
  }

  /// Reads what the app before this start left to do. A store that cannot be read counts as left to do.
  Future<void> _recall() async {
    try {
      final kept = await _store.read();
      if (kept != PushAddress.free) _registered = true;
      if (kept == PushAddress.giveUp) _stale = true;
    } on Object catch (e, st) {
      _stale = _registered = true;
      TraceLogger.instance.warn('push', 'the state of the address was not read', error: e.runtimeType, stackTrace: st);
    }
  }

  /// Writes down where the address stands.
  Future<void> _remember() async {
    try {
      // what is left to do ends only with the address itself, whatever a later take-off achieved
      final giveUp = _stale || (_registered && _untold > 0);
      await _store.write(giveUp ? PushAddress.giveUp : (_registered ? PushAddress.held : PushAddress.free));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('push', 'the state of the address was not kept', error: e.runtimeType, stackTrace: st);
    }
  }

  /// Whether the address may be registered: one that has to be given up is given up first, and stays unregistered when that
  /// fails. The next start, address, server or person tries again.
  Future<bool> _addressIsFree() async {
    await _remembered;
    await _givingUp;
    if (_stale) await _giveUpAddress();
    return !_stale;
  }

  /// Gives up the device's address, so that a server which could not be told sends to nobody. The next one is registered
  /// like every new address. Whoever asks while an attempt is under way waits for that one.
  Future<void> _giveUpAddress() => _givingUp ??= _renew().whenComplete(() => _givingUp = null);

  /// One attempt to replace the address; [_stale] says afterwards whether it still has to be done.
  Future<void> _renew() async {
    final old = _endpoint;
    try {
      await _renewAddress().timeout(NetTimeouts.request);
      _stale = false;
      _registered = false;
      if (_endpoint == old) _endpoint = null;
      await _remember();
    } on Object catch (e, st) {
      TraceLogger.instance.error('push', 'the address of this device was not given up', error: e.runtimeType, stackTrace: st);
    }
  }

  /// Takes the device off every server and forgets its address: push is off on this device.
  Future<void> forget() async {
    final endpoint = _endpoint;
    _endpoint = null;
    if (endpoint == null || !await _takeOffEverywhere(endpoint)) return;
    _registered = false;
    await _remember();
  }

  /// Asks every server to forget [endpoint], and says whether each of them did; nothing is asked of a device that never had
  /// one.
  Future<bool> _takeOffEverywhere(String? endpoint) async {
    if (endpoint == null) return true;
    var all = true;
    final complete = await _each((server) async {
      _held.remove(server.source);
      if (!await _ask(server, 'push endpoint removal failed', () => server.remove(endpoint))) all = false;
    });
    return all && complete;
  }

  /// Saves [endpoint] at [server] unless it already holds it for this account; [again] saves it all the same.
  Future<void> _register(PushServer server, String endpoint, {bool again = false}) async {
    if (_leaving || _stale || endpoint != _endpoint) return;
    if (!again && _held[server.source] == (server.account, endpoint)) return;
    if (!_registered) {
      // before the server is asked: the app may end before its answer
      _registered = true;
      await _remember();
      if (_leaving || _stale || endpoint != _endpoint) return;
    }
    await _ask(server, 'push endpoint save failed', () async {
      if (await server.register(endpoint)) _held[server.source] = (server.account, endpoint);
    });
  }

  /// Runs [ask] for every known server, each in its own turn, and says whether these are all of them.
  Future<bool> _each(Future<void> Function(PushServer server) ask) async {
    final (:servers, :complete) = await _known();
    await Future.wait([for (final server in servers) _inTurn(server.source, () => ask(server))]);
    return complete;
  }

  /// The servers as far as they can be read, and whether these are all of them.
  Future<({List<PushServer> servers, bool complete})> _known() async {
    try {
      return (servers: await _servers(), complete: true);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('push', 'the servers of this device were not read', error: e.runtimeType, stackTrace: st);
      return (servers: const <PushServer>[], complete: false);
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

  /// One question to one server, given up after [limit]; true when it was answered. A failure is written down by its kind alone: neither the server nor the device nor a member
  /// is named.
  Future<bool> _ask(
    PushServer server,
    String failed,
    Future<void> Function() question, {
    Duration limit = NetTimeouts.request,
  }) async {
    try {
      await question().timeout(limit);
      return true;
    } on Object catch (e, st) {
      TraceLogger.instance.error('push', failed, error: e.runtimeType, stackTrace: st);
      return false;
    }
  }
}
