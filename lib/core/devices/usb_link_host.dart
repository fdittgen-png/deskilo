// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- this computer as the host of boards on its cables: the ports a board may be on, and for each port connected
// the relay that carries its streams to the installation, while this app stays open. What a board says of itself (its
// hello) is shown, never trusted. Where the person allows each port first (Android), a refused port is kept as such
// until it is asked again or unplugged; a board that answers without the link is shown as one to update.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../trace/trace_logger.dart';

import 'data/usb_link_hello.dart';
import 'usb_link_relay.dart';
import 'usb_serial.dart';

/// A board connected through this computer: its port, and what it said of itself (null until it says it).
@immutable
class UsbLinkBoard {
  const UsbLinkBoard(this.path, {this.hello, this.outdated = false});

  final String path;
  final UsbLinkBoardHello? hello;

  /// The board answers without the link: its firmware predates it.
  final bool outdated;
}

/// What became of connecting a board.
enum UsbLinkStart { started, refused, failed }

class UsbLinkHost extends ChangeNotifier {
  UsbLinkHost({
    required this._ports,
    required this._connect,
    required this._installationHost,
  }) {
    if (_ports case final UsbSerialAccess access) {
      _changes = access.changes.listen((_) {
        // a port unplugged is asked again when it comes back
        _refused.retainAll(ports());
        notifyListeners();
      });
    }
  }

  final UsbSerialPorts? _ports;
  final UsbLinkConnect? _connect;
  final String Function() _installationHost;
  final _relays = <String, (UsbSerialPort, UsbLinkRelay)>{};
  final _boards = <String, UsbLinkBoard>{};
  final _refused = <String>{};
  StreamSubscription<void>? _changes;
  bool _disposed = false;

  /// Whether this computer can host a board at all (a native app with serial ports; never the web).
  bool get available => _ports != null && _connect != null;

  /// The ports a board may be on now.
  List<String> ports() => _ports?.list() ?? const [];

  /// The boards connected through this computer, by port.
  Map<String, UsbLinkBoard> get boards => Map.unmodifiable(_boards);

  /// The ports the person did not allow the app to use.
  Set<String> get refused => Set.unmodifiable(_refused);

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

  /// Connects the board on [path] to the installation through this computer; false when its port cannot be opened.
  bool start(String path) {
    final ports = _ports, connect = _connect;
    if (ports == null || connect == null) return false;
    if (_relays.containsKey(path)) return true;
    final UsbSerialPort port;
    try {
      port = ports.open(path);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'devices',
        'a board port could not be opened',
        error: e,
        stackTrace: st,
      );
      return false;
    }
    final relay = UsbLinkRelay(
      fromBoard: port.bytes,
      toBoard: port.write,
      connect: connect,
      installationHost: _installationHost(),
    );
    _relays[path] = (port, relay);
    _boards[path] = UsbLinkBoard(path);
    relay.hellos.listen((hello) {
      if (!_relays.containsKey(path)) return;
      _boards[path] = UsbLinkBoard(path, hello: hello);
      notifyListeners();
    });
    relay.outdated.listen((_) {
      // a board that named itself already speaks the link: what follows is not its firmware's age
      if (!_relays.containsKey(path) || _boards[path]?.hello != null) return;
      _boards[path] = UsbLinkBoard(path, outdated: true);
      notifyListeners();
    });
    // a cable pulled ends the port's bytes and so the relay: the board is no longer connected through this computer
    unawaited(relay.done.then((_) => stop(path)));
    relay.start();
    notifyListeners();
    return true;
  }

  /// Ends the board's streams and closes its port.
  Future<void> stop(String path) async {
    final held = _relays.remove(path);
    _boards.remove(path);
    if (held == null) return;
    if (!_disposed) notifyListeners();
    await held.$2.stop();
    await held.$1.close();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes?.cancel());
    for (final path in [..._relays.keys]) {
      unawaited(stop(path));
    }
    super.dispose();
  }
}
