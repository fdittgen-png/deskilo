// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- this computer as the host of boards on its cables: the ports a board may be on, and for each port connected
// the relay that carries its streams to the installation, while this app stays open. What a board says of itself (its
// hello) is shown, never trusted. Where the person allows each port first (Android), a refused port is kept as such
// until it is asked again or unplugged; a board that answers without the link is shown as one to update.
// #5125 -- a board this computer hosts is found again by itself: after the cable is pulled and plugged in again, the
// computer slept, the board came back on another port, or the app started again (the boards hosted are kept on this
// device by their hello id). The search tries the ports a board's link may be on, with a growing pause and an end
// (usb_recovery_waits.dart); a port it opens is given back when no board it looks for names itself there. One relay per
// board: a board heard on a second port keeps the first. A port another program holds is never taken: its refusal is
// kept for the person to read. While the installer writes a board, its port is lent to it; once written, the board is
// taken on its link port as it starts.
// #5127 -- a board taken so is told on [UsbLinkHost.adopted]: the installer waits on it for the board it wrote.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trace/trace_logger.dart';

import 'board_proof.dart';
import 'data/usb_link_hello.dart';
import 'device_code.dart' show BoardProfile;
import 'usb_hosted_boards.dart';
import 'usb_link_relay.dart';
import 'usb_port_info.dart';
import 'usb_recovery_waits.dart';
import 'usb_serial.dart';
import 'usb_serial_refusal.dart';

/// A board connected through this computer: its port, and what it said of itself (null until it says it).
@immutable
class UsbLinkBoard {
  const UsbLinkBoard(this.path, {this.hello, this.outdated = false, this.searching = false});

  final String path;
  final UsbLinkBoardHello? hello;

  /// The board answers without the link: its firmware predates it.
  final bool outdated;

  /// The port is open only while this computer looks for a board it hosts: given back unless that board names itself.
  final bool searching;
}

/// A board this computer hosts and looks for again: the port it was last on, the tries so far, and whether the search
/// ended without it.
@immutable
class UsbLinkSought {
  const UsbLinkSought(this.lastPath, {required this.tries, required this.gaveUp});

  final String lastPath;
  final int tries;
  final bool gaveUp;
}

/// What became of connecting a board.
enum UsbLinkStart { started, refused, failed }

class _Held {
  _Held(this.port, this.relay, {required this.searching});

  final UsbSerialPort port;
  final UsbLinkRelay relay;
  bool searching;
  Timer? hello;
}

class _Search {
  _Search(this.lastPath) : since = Stopwatch()..start();

  final String lastPath;
  final Stopwatch since;
  int tries = 0;
  bool gaveUp = false;
}

/// A board just written by the installer on [path]: its link may come up on another port, of [profile]'s link role.
class _Adoption {
  _Adoption(this.path, this.profile, this.before) : since = Stopwatch()..start();

  final String path;
  final BoardProfile profile;
  final Set<String> before;
  final Stopwatch since;
}

class UsbLinkHost extends ChangeNotifier {
  UsbLinkHost({
    required this._ports,
    required this._connect,
    required this._installationHost,
    HostedBoardsStore? hosted,
    Future<RecoveryWaits> Function()? recovery,
    @visibleForTesting this.unit = _second,
  }) : _hostedStore = hosted,
       _recovery = recovery ?? (() async => RecoveryWaits()) {
    if (_ports case final UsbSerialAccess access) {
      _changes = access.changes.listen((_) {
        // a port unplugged is asked again when it comes back
        _refused.retainAll(ports());
        _problems.removeWhere((p, _) => !ports().contains(p));
        notifyListeners();
        // a port that came is looked at soon, whatever the pause had grown to
        for (final s in _sought.values) {
          s.tries = 0;
        }
        _schedule(soon: true);
      });
    }
    if (hosted != null) unawaited(_resume(hosted));
  }

  static const _second = Duration(seconds: 1);

  final UsbSerialPorts? _ports;
  final UsbLinkConnect? _connect;
  final String Function() _installationHost;
  final HostedBoardsStore? _hostedStore;
  final Future<RecoveryWaits> Function() _recovery;

  /// The length of one second of the search's limits (shorter in tests).
  final Duration unit;

  final _relays = <String, _Held>{};
  final _boards = <String, UsbLinkBoard>{};
  final _refused = <String>{};
  final _problems = <String, UsbSerialProblem>{};
  final _lent = <String>{};
  final _hosted = <String, String>{};
  final _sought = <String, _Search>{};
  final _adoptions = <_Adoption>[];
  final _adopted = StreamController<UsbLinkBoardHello>.broadcast();
  StreamSubscription<void>? _changes;
  Timer? _next;
  bool _searching = false;
  bool _disposed = false;
  List<String>? _describedFor;
  List<UsbPortInfo> _described = const [];

  /// #5124 -- the installation this app is signed in to: the only place a board's streams go.
  String get installation => _installationHost();

  /// #5127 -- the hello of each board taken on its link port after the installer wrote it.
  Stream<UsbLinkBoardHello> get adopted => _adopted.stream;

  /// Whether this computer can host a board at all (a native app with serial ports; never the web).
  bool get available => _ports != null && _connect != null;

  /// The ports a board may be on now.
  List<String> ports() => _ports?.list() ?? const [];

  /// The boards connected through this computer, by port.
  Map<String, UsbLinkBoard> get boards => Map.unmodifiable(_boards);

  /// The ports the person did not allow the app to use.
  Set<String> get refused => Set.unmodifiable(_refused);

  /// #5124 -- the ports whose last opening failed (another app holds them, or the cable is bad), until one opens or is
  /// unplugged.
  Set<String> get busy => Set.unmodifiable(_problems.keys);

  /// #5125 -- why each port of [busy] failed to open.
  Map<String, UsbSerialProblem> get problems => Map.unmodifiable(_problems);

  /// #5125 -- the boards this computer hosts that are not connected now, by hello id: looked for, or no longer.
  Map<String, UsbLinkSought> get sought => {
    for (final MapEntry(key: id, value: s) in _sought.entries)
      id: UsbLinkSought(s.lastPath, tries: s.tries, gaveUp: s.gaveUp),
  };

  /// #5125 -- what the ports are, before they are opened (none where the platform cannot say), read again when the
  /// ports change.
  List<UsbPortInfo> describe() {
    final described = _ports;
    if (described is! UsbSerialDescribe) return const [];
    final now = ports();
    if (!listEquals(now, _describedFor)) {
      _describedFor = now;
      _described = (described as UsbSerialDescribe).describe();
    }
    return _described;
  }

  /// #5124 -- sends [challenge] to the board on [path] and waits at most [within] for its answer; null when no board is
  /// connected there, or none answered in time.
  Future<BoardProofAnswer?> challenge(String path, List<int> challenge, {required Duration within}) async =>
      await _relays[path]?.relay.challenge(challenge, within: within);

  /// #5124 -- whether this computer reaches the installation a board's streams go to, within [within]: true when a
  /// connection to it on 443 opened, false when it failed, null when it took longer.
  Future<bool?> reachable({required Duration within}) async {
    final connect = _connect;
    if (connect == null) return false;
    final opening = connect(_installationHost(), 443);
    try {
      final socket = await opening.timeout(within);
      await socket.close();
      return true;
    } on TimeoutException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the installation did not answer in time', error: e, stackTrace: st);
      // a connection that opens after the limit is closed, never kept
      opening.then((socket) => socket.close()).ignore();
      return null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'the installation could not be reached', error: e, stackTrace: st);
      return false;
    }
  }

  /// Connects the board on [path], first asking the person for its port where the platform wants that.
  Future<UsbLinkStart> connect(String path) async {
    if (_ports case final UsbSerialAccess access when !_relays.containsKey(path)) {
      final answer = await access.request(path);
      if (_disposed) return UsbLinkStart.failed;
      switch (answer) {
        case UsbSerialAccessResult.refused:
          _refused.add(path);
          notifyListeners();
          return UsbLinkStart.refused;
        case UsbSerialAccessResult.failed:
          return UsbLinkStart.failed;
        case UsbSerialAccessResult.granted:
          _refused.remove(path);
      }
    }
    return start(path) ? UsbLinkStart.started : UsbLinkStart.failed;
  }

  /// Connects the board on [path] to the installation through this computer; false when its port cannot be opened. A
  /// port open while looking for a board becomes the person's.
  bool start(String path) {
    if (_relays[path] case final held?) {
      _keep(path, held);
      notifyListeners();
      return true;
    }
    return _open(path, searching: false);
  }

  /// Ends the board's streams and closes its port; the person stopped it, so it is no longer hosted here.
  Future<void> stop(String path) async {
    if (_boards[path]?.hello?.id case final id?) _forget(id);
    await _end(path, seek: false);
  }

  /// #5125 -- stops looking for the board [id]: it is no longer hosted here.
  void forget(String id) {
    _forget(id);
    if (!_disposed) notifyListeners();
  }

  /// #5125 -- lends [path] to [use] (the installer), so nothing else opens it meanwhile; a board relayed on it is let go
  /// first. Once [use] has written a board of [adopt], the board is taken on its link port as it starts, without a
  /// Connect; when [use] fails, a board hosted there is looked for again.
  Future<T> lend<T>(String path, Future<T> Function() use, {BoardProfile? adopt}) async {
    _lent.add(path);
    final before = ports().toSet();
    final hostedHere = _boards[path]?.hello?.id;
    await _end(path, seek: false);
    try {
      final done = await use();
      if (adopt != null && !_disposed) _adoptions.add(_Adoption(path, adopt, before));
      return done;
    } on Object {
      if (hostedHere != null && _hosted.containsKey(hostedHere)) _seek(hostedHere, path);
      rethrow;
    } finally {
      _lent.remove(path);
      _schedule(soon: true);
      if (!_disposed) notifyListeners();
    }
  }

  bool _open(String path, {required bool searching}) {
    final ports = _ports, connect = _connect;
    if (ports == null || connect == null || _lent.contains(path)) return false;
    final UsbSerialPort port;
    try {
      port = ports.open(path);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'a board port could not be opened', error: e, stackTrace: st);
      // a port another program holds is never taken: the refusal is kept for the person to read
      _problems[path] = e is UsbSerialRefused ? e.problem : UsbSerialProblem.failed;
      if (!_disposed) notifyListeners();
      return false;
    }
    _problems.remove(path);
    final relay = UsbLinkRelay(
      fromBoard: port.bytes,
      toBoard: port.write,
      connect: connect,
      installationHost: _installationHost(),
    );
    final held = _Held(port, relay, searching: searching);
    _relays[path] = held;
    _boards[path] = UsbLinkBoard(path, searching: searching);
    if (searching) {
      unawaited(
        _recovery().then((w) {
          if (_relays[path] == held && held.searching) held.hello = Timer(w.hello(unit: unit), () => _giveBack(path));
        }),
      );
    }
    relay.hellos.listen((hello) => _heard(path, held, hello));
    relay.outdated.listen((_) {
      // a board that named itself already speaks the link: what follows is not its firmware's age
      if (_relays[path] != held || _boards[path]?.hello != null || held.searching) return;
      _boards[path] = UsbLinkBoard(path, outdated: true);
      notifyListeners();
    });
    // a cable pulled, or a computer that slept, ends the port's bytes and so the relay: the board is looked for again
    unawaited(relay.done.then((_) => _relays[path] == held ? _end(path) : null));
    relay.start();
    notifyListeners();
    return true;
  }

  void _heard(String path, _Held held, UsbLinkBoardHello hello) {
    if (_relays[path] != held) return;
    // one relay per board: a board heard on a second port keeps the first
    if (_relays.keys.any((p) => p != path && _boards[p]?.hello?.id == hello.id)) {
      TraceLogger.instance.warn('devices', 'a board already connected answered on a second port: it is left there');
      unawaited(_end(path, seek: false));
      return;
    }
    if (held.searching) {
      final adoption = _adoptions.where((a) => _adopts(a, path)).firstOrNull;
      if (!_sought.containsKey(hello.id) && adoption == null) {
        // a board this computer does not host: its port is given back
        unawaited(_end(path, seek: false));
        return;
      }
      _adoptions.remove(adoption);
      if (adoption != null) _adopted.add(hello);
    }
    _boards[path] = UsbLinkBoard(path, hello: hello);
    _keep(path, held);
    _sought.remove(hello.id);
    _remember(hello.id, path);
    notifyListeners();
  }

  void _keep(String path, _Held held) {
    held
      ..searching = false
      ..hello?.cancel();
    if (_boards[path] case final b? when b.searching) _boards[path] = UsbLinkBoard(path, hello: b.hello);
  }

  void _giveBack(String path) {
    if (_relays[path]?.searching ?? false) unawaited(_end(path, seek: false));
  }

  /// Ends the relay on [path] and closes its port; a hosted board whose relay ended by itself is looked for again.
  Future<void> _end(String path, {bool seek = true}) async {
    final held = _relays.remove(path);
    final board = _boards.remove(path);
    if (held == null) return;
    held.hello?.cancel();
    final id = board?.hello?.id;
    if (seek && !held.searching && id != null && _hosted.containsKey(id)) _seek(id, path);
    if (!_disposed) notifyListeners();
    await held.relay.stop();
    await held.port.close();
  }

  void _seek(String id, String lastPath) {
    if (_disposed) return;
    _sought[id] = _Search(lastPath);
    _schedule();
  }

  void _forget(String id) {
    _sought.remove(id);
    if (_hosted.remove(id) != null) unawaited(_hostedStore?.write({..._hosted}));
  }

  void _remember(String id, String path) {
    if (_hosted[id] == path) return;
    _hosted[id] = path;
    unawaited(_hostedStore?.write({..._hosted}));
  }

  Future<void> _resume(HostedBoardsStore store) async {
    final kept = await store.read();
    if (_disposed) return;
    for (final MapEntry(key: id, value: path) in kept.entries) {
      _hosted[id] = path;
      if (!_boards.values.any((b) => b.hello?.id == id)) _sought[id] = _Search(path);
    }
    _schedule(soon: true);
    notifyListeners();
  }

  bool _adopts(_Adoption a, String path) {
    final info = describe().where((i) => i.path == path).firstOrNull;
    if (info != null && info.boards.isNotEmpty) return info.mayCarryLinkOf(a.profile);
    // a port of unknown kind: the one written, or one that came since
    return path == a.path || !a.before.contains(path);
  }

  /// Plans the next try: after the pause the tries so far call for, or at once when [soon].
  void _schedule({bool soon = false}) {
    if (_disposed || _searching) return;
    final looking = _sought.values.where((s) => !s.gaveUp);
    if (looking.isEmpty && _adoptions.isEmpty) return;
    final tries = looking.isEmpty ? 0 : looking.map((s) => s.tries).reduce((a, b) => a < b ? a : b);
    unawaited(
      _recovery().then((w) {
        if (_disposed || _searching) return;
        _next?.cancel();
        _next = Timer(soon ? Duration.zero : w.pause(tries, unit: unit), _search);
      }),
    );
  }

  /// One try: every port a sought or just-written board's link may be on, not held here and not lent, is opened to
  /// hear who is on it; a search past its end stops.
  Future<void> _search() async {
    if (_disposed || _searching) return;
    _searching = true;
    try {
      final w = await _recovery();
      if (_disposed) return;
      for (final s in _sought.values) {
        if (s.since.elapsed > w.giveUp(unit: unit)) s.gaveUp = true;
      }
      _adoptions.removeWhere((a) => a.since.elapsed > w.giveUp(unit: unit));
      final looking = _sought.values.where((s) => !s.gaveUp).toList();
      if (looking.isEmpty && _adoptions.isEmpty) return;
      final kinds = {for (final i in describe()) i.path: i};
      final last = {for (final s in looking) s.lastPath};
      final candidates = [
        for (final p in ports())
          if (!_relays.containsKey(p) && !_lent.contains(p) && !_refused.contains(p))
            if ((looking.isNotEmpty && (kinds[p]?.mayCarryLink ?? true)) || _adoptions.any((a) => _adopts(a, p))) p,
      ]..sort((a, b) => (last.contains(a) ? 0 : 1).compareTo(last.contains(b) ? 0 : 1));
      for (final p in candidates) {
        if (await _mayOpen(p)) _open(p, searching: true);
      }
      for (final s in looking) {
        s.tries++;
      }
    } finally {
      _searching = false;
      if (!_disposed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  /// Where the person allows each port first, a port is opened only once allowed; asking again is the system's.
  Future<bool> _mayOpen(String path) async {
    if (_ports case final UsbSerialAccess access) {
      final answer = await access.request(path);
      if (answer == UsbSerialAccessResult.refused) _refused.add(path);
      return answer == UsbSerialAccessResult.granted && !_disposed;
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    unawaited(_adopted.close());
    unawaited(_changes?.cancel());
    for (final path in [..._relays.keys]) {
      unawaited(_end(path, seek: false));
    }
    super.dispose();
  }
}
