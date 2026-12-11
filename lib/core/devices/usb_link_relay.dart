// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the app's side of a board's USB link: it reads the board's frames from the cable and carries each stream to
// the installation over a socket of this computer, and the installation's bytes back. It never reads them: the board runs
// TLS end to end over the stream, so the app only ever relays ciphertext and never holds the board's secrets. A stream is
// opened only to the installation this app is signed in to, on 443; anything else is refused in a frame.
import 'dart:async';
import 'dart:convert';

import 'usb_link_frame.dart';

/// A connection of this computer to the installation: bytes in, bytes out, an end.
abstract interface class UsbLinkSocket {
  Stream<List<int>> get bytes;
  void add(List<int> data);
  Future<void> close();
}

/// Opens a connection of this computer to [host] on [port].
typedef UsbLinkConnect = Future<UsbLinkSocket> Function(String host, int port);

/// Why the relay refused a stream the board asked for, as the board reads it in an error frame.
abstract final class UsbLinkRefusals {
  static const host = 'host_refused';
  static const unreachable = 'unreachable';
  static const unknownStream = 'unknown_stream';
}

/// What the board said of itself in its hello: its id and firmware, as it sent them.
typedef UsbLinkHello = Map<String, Object?>;

/// Relays one board's streams between its cable ([fromBoard] / [toBoard]) and the installation at [installationHost].
class UsbLinkRelay {
  UsbLinkRelay({
    required this.fromBoard,
    required this.toBoard,
    required this.connect,
    required String installationHost,
  }) : _host = installationHost.toLowerCase();

  /// The cable's bytes from the board, and how bytes are written to it.
  final Stream<List<int>> fromBoard;
  final void Function(List<int> bytes) toBoard;

  /// How this computer reaches the installation.
  final UsbLinkConnect connect;
  final String _host;
  final _reader = UsbLinkReader();
  final _sockets = <int, UsbLinkSocket>{};
  final _hello = StreamController<UsbLinkHello>.broadcast();
  StreamSubscription<List<int>>? _cable;

  /// The board's hellos: who is on the cable, for the app to show it.
  Stream<UsbLinkHello> get hellos => _hello.stream;

  /// The streams open now.
  int get openStreams => _sockets.length;

  /// Starts reading the cable; [stop] ends every stream.
  void start() => _cable ??= fromBoard.listen((bytes) {
    for (final d in _reader.feed(bytes)) {
      final frame = d.frame;
      if (frame != null) unawaited(_take(frame));
    }
  }, onDone: () => unawaited(stop()));

  /// The cable is gone or the relay is stopped: every stream ends, as a lost network ends it for the board.
  Future<void> stop() async {
    await _cable?.cancel();
    _cable = null;
    final open = [..._sockets.values];
    _sockets.clear();
    for (final s in open) {
      await s.close();
    }
  }

  Future<void> _take(UsbLinkFrame f) async {
    switch (f.kind) {
      case UsbLinkKind.hello:
        try {
          _hello.add(
            (jsonDecode(utf8.decode(f.payload)) as Map).cast<String, Object?>(),
          );
        } on FormatException {
          // a hello that is not JSON names nobody: the streams still work
        }
      case UsbLinkKind.open:
        await _open(f.stream, utf8.decode(f.payload, allowMalformed: true));
      case UsbLinkKind.data:
        final s = _sockets[f.stream];
        if (s == null) {
          _send(
            f.stream,
            UsbLinkKind.error,
            utf8.encode(UsbLinkRefusals.unknownStream),
          );
        } else {
          s.add(f.payload);
        }
      case UsbLinkKind.close:
        await _sockets.remove(f.stream)?.close();
      case UsbLinkKind.error:
        await _sockets.remove(f.stream)?.close();
    }
  }

  Future<void> _open(int stream, String target) async {
    final at = target.lastIndexOf(':');
    final host = at < 0 ? '' : target.substring(0, at).toLowerCase();
    final port = at < 0 ? null : int.tryParse(target.substring(at + 1));
    // only the installation this app is signed in to, only on 443: the cable is no route to anywhere else
    if (host != _host || port != 443 || _sockets.containsKey(stream)) {
      _send(stream, UsbLinkKind.error, utf8.encode(UsbLinkRefusals.host));
      return;
    }
    final UsbLinkSocket socket;
    try {
      socket = await connect(host, 443);
    } on Object {
      // trace-exempt: the board is told, as a lost network tells it, and tries again on its own schedule
      _send(
        stream,
        UsbLinkKind.error,
        utf8.encode(UsbLinkRefusals.unreachable),
      );
      return;
    }
    _sockets[stream] = socket;
    socket.bytes.listen(
      (data) {
        for (var i = 0; i < data.length; i += usbLinkMaxPayload) {
          final end = i + usbLinkMaxPayload > data.length
              ? data.length
              : i + usbLinkMaxPayload;
          _send(stream, UsbLinkKind.data, data.sublist(i, end));
        }
      },
      onDone: () {
        if (_sockets.remove(stream) != null) {
          _send(stream, UsbLinkKind.close, const []);
        }
      },
      onError: (Object _) {
        // trace-exempt: an installation that drops the connection ends the stream for the board, nothing more
        if (_sockets.remove(stream) != null) {
          _send(
            stream,
            UsbLinkKind.error,
            utf8.encode(UsbLinkRefusals.unreachable),
          );
        }
      },
    );
  }

  void _send(int stream, UsbLinkKind kind, List<int> payload) => toBoard(
    UsbLinkFrame(stream: stream, kind: kind, payload: payload).encode(),
  );
}
