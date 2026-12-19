// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the app's side of a board's USB link: it reads the board's frames from the cable and carries each stream to
// the installation over a socket of this computer, and the installation's bytes back. It never reads them: the board runs
// TLS end to end over the stream, so the app only ever relays ciphertext and never holds the board's secrets. A stream is
// opened only to the installation this app is signed in to, on 443, at most [UsbLinkRelay.maxStreams] at a time; the
// board sends on a stream only once the app answered `accepted`. Both directions are paced: a stream whose bytes the
// installation does not take in time is closed, and the installation's bytes wait while the cable is busy.
import 'dart:async';
import 'dart:convert';

import 'package:meta/meta.dart' show visibleForTesting;

import '../trace/trace_logger.dart';
import 'board_proof.dart';
import 'data/usb_link_hello.dart';
import 'data/usb_link_proof.dart';
import 'usb_link_frame.dart';

/// A connection of this computer to the installation: bytes in, bytes out (done when written), an end.
abstract interface class UsbLinkSocket {
  Stream<List<int>> get bytes;
  Future<void> add(List<int> data);
  Future<void> close();
}

/// Opens a connection of this computer to [host] on [port].
typedef UsbLinkConnect = Future<UsbLinkSocket> Function(String host, int port);

/// Why the relay refused or ended a stream, as the board reads it in an error frame.
abstract final class UsbLinkRefusals {
  static const host = 'host_refused';
  static const busy = 'busy';
  static const unreachable = 'unreachable';
  static const unknownStream = 'unknown_stream';
  static const overflow = 'overflow';
}


/// Relays one board's streams between its cable ([fromBoard] / [toBoard]) and the installation at [installationHost].
class UsbLinkRelay {
  UsbLinkRelay({
    required this.fromBoard,
    required this.toBoard,
    required this.connect,
    required String installationHost,
  }) : _host = installationHost.toLowerCase();

  /// The most streams open or opening at once: the board needs one, two at most.
  static const maxStreams = 2;

  /// Refusal frames waiting for the cable, past which a further refusal is dropped: the board learns the same from
  /// its stream's silence, and a board sending frames for streams it has not got cannot grow the app's queue.
  static const maxPendingRefusals = 32;

  /// The most bytes of a stream waiting for the installation to take them; past it the stream is closed.
  static const maxQueued = 64 * 1024;

  /// The bytes a board may send before its first frame: more than any frame holds. Past them, with no frame read, the
  /// board's firmware is taken to predate the link (it writes its log, not frames).
  static const maxUnframed = 2 * 1024;

  /// The cable's bytes from the board, and how bytes are written to it (done when written).
  final Stream<List<int>> fromBoard;
  final FutureOr<void> Function(List<int> bytes) toBoard;

  /// How this computer reaches the installation.
  final UsbLinkConnect connect;
  final String _host;
  final _reader = UsbLinkReader();
  final _sockets = <int, UsbLinkSocket>{};
  final _opening = <int>{};
  // connects not yet returned, whatever became of their streams: a board looping open/close never starts more
  var _connecting = 0;
  var _pendingOut = 0;
  final _writes = <int, Future<void>>{};
  final _queued = <int, int>{};
  final _hello = StreamController<UsbLinkBoardHello>.broadcast();
  final _outdated = StreamController<void>.broadcast();
  var _framed = false;
  var _unframed = 0;
  var _saidOutdated = false;
  Future<void> _cableOut = Future<void>.value();
  StreamSubscription<List<int>>? _cable;
  bool _stopped = false;
  final _done = Completer<void>();
  // #5124 -- the challenge waiting for its answer: its hex and who waits; an answer to any other is stale and ignored
  ({String hex, Completer<BoardProofAnswer?> answer})? _asked;

  /// The board's hellos: who is on the cable, for the app to show it (never to decide by).
  Stream<UsbLinkBoardHello> get hellos => _hello.stream;

  /// Once, when the board answers without the link this app speaks: bytes but no frame, a frame of another version of
  /// the link, or a hello that names no board. Its firmware predates the link and is to be updated.
  Stream<void> get outdated => _outdated.stream;

  /// The streams open now.
  int get openStreams => _sockets.length;

  /// Frames waiting for the cable.
  @visibleForTesting
  int get pendingOut => _pendingOut;

  /// Done when the relay stopped: its cable ended, or [stop] was called.
  Future<void> get done => _done.future;

  /// #5124 -- sends [challenge] to the board and waits at most [within] for its answer to it: null when none came in
  /// time, the cable ended, or a newer challenge replaced this one. An answer to an earlier challenge is not taken.
  Future<BoardProofAnswer?> challenge(List<int> challenge, {required Duration within}) async {
    if (_stopped) return null;
    _asked?.answer.complete(null);
    final asked = (hex: boardChallengeHex(challenge), answer: Completer<BoardProofAnswer?>());
    _asked = asked;
    _send(0, UsbLinkKind.challenge, challenge);
    final timer = Timer(within, () {
      if (!asked.answer.isCompleted) asked.answer.complete(null);
    });
    try {
      return await asked.answer.future;
    } finally {
      timer.cancel();
      if (identical(_asked, asked)) _asked = null;
    }
  }

  void _answered(List<int> payload) {
    final asked = _asked;
    final answer = boardProofAnswerOf(payload);
    if (asked == null || answer == null || answer.challenge != asked.hex || asked.answer.isCompleted) return;
    asked.answer.complete(answer);
  }

  /// Starts reading the cable; [stop] ends every stream.
  void start() => _cable ??= fromBoard.listen((bytes) {
    for (final d in _reader.feed(bytes)) {
      final frame = d.frame;
      if (frame != null) {
        _framed = true;
        _take(frame);
      } else if (d.refusal == UsbLinkRefusal.version) {
        _sayOutdated();
      }
    }
    if (!_framed && (_unframed += bytes.length) > maxUnframed) _sayOutdated();
  }, onDone: () => unawaited(stop()));

  void _sayOutdated() {
    if (_saidOutdated) return;
    _saidOutdated = true;
    _outdated.add(null);
  }

  /// The cable is gone or the relay is stopped: every stream ends, as a lost network ends it for the board.
  Future<void> stop() async {
    _stopped = true;
    if (_asked?.answer case final waiting? when !waiting.isCompleted) waiting.complete(null);
    await _cable?.cancel();
    _cable = null;
    _opening.clear();
    final open = [..._sockets.values];
    _sockets.clear();
    for (final s in open) {
      await s.close();
    }
    if (!_done.isCompleted) _done.complete();
  }

  void _take(UsbLinkFrame f) {
    switch (f.kind) {
      case UsbLinkKind.hello:
        if (UsbLinkBoardHello.fromPayload(f.payload) case final hello?) {
          _hello.add(hello);
        } else {
          _sayOutdated();
        }
      case UsbLinkKind.open:
        unawaited(
          _open(f.stream, utf8.decode(f.payload, allowMalformed: true)),
        );
      case UsbLinkKind.data:
        _forward(f.stream, f.payload);
      case UsbLinkKind.close || UsbLinkKind.error:
        _end(f.stream);
      case UsbLinkKind.proof:
        _answered(f.payload);
      case UsbLinkKind.accepted || UsbLinkKind.challenge:
        // only the app accepts a stream or challenges; a board that sends either is not answered
        break;
    }
  }

  Future<void> _open(int stream, String target) async {
    final at = target.lastIndexOf(':');
    final host = at < 0 ? '' : target.substring(0, at).toLowerCase();
    final port = at < 0 ? null : int.tryParse(target.substring(at + 1));
    // only the installation this app is signed in to, only on 443: the cable is no route to anywhere else
    if (host != _host || port != 443) {
      return _refuse(stream, UsbLinkRefusals.host);
    }
    // one socket per stream, and few streams: an open while the stream is open or opening is refused, never raced
    if (_sockets.containsKey(stream) ||
        _opening.contains(stream) ||
        _sockets.length + _opening.length >= maxStreams ||
        _connecting >= maxStreams) {
      return _refuse(stream, UsbLinkRefusals.busy);
    }
    _opening.add(stream);
    final UsbLinkSocket socket;
    _connecting++;
    try {
      socket = await connect(host, 443);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'a board stream could not reach the installation', error: e, stackTrace: st);
      // the board is told, as a lost network tells it, and tries again on its own schedule
      if (_opening.remove(stream)) {
        _send(
          stream,
          UsbLinkKind.error,
          utf8.encode(UsbLinkRefusals.unreachable),
        );
      }
      return;
    } finally {
      _connecting--;
    }
    // the stream was closed, or the relay stopped, while the socket was being opened: it is not kept
    if (!_opening.remove(stream) || _stopped) {
      await socket.close();
      return;
    }
    _sockets[stream] = socket;
    _queued[stream] = 0;
    _send(stream, UsbLinkKind.accepted, const []);
    late final StreamSubscription<List<int>> sub;
    sub = socket.bytes.listen(
      (data) {
        // the installation's bytes wait while the cable is busy
        sub.pause();
        for (var i = 0; i < data.length; i += usbLinkMaxPayload) {
          final end = i + usbLinkMaxPayload > data.length
              ? data.length
              : i + usbLinkMaxPayload;
          _send(stream, UsbLinkKind.data, data.sublist(i, end));
        }
        unawaited(_cableOut.whenComplete(sub.resume));
      },
      onDone: () {
        if (_sockets.remove(stream) != null) {
          _send(stream, UsbLinkKind.close, const []);
        }
      },
      onError: (Object e, StackTrace st) {
        TraceLogger.instance.warn('devices', 'the installation dropped a board stream', error: e, stackTrace: st);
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

  /// The board's bytes on [stream], to the installation in order; a stream the installation does not keep up with ends.
  void _forward(int stream, List<int> data) {
    final socket = _sockets[stream];
    if (socket == null) {
      return _refuse(stream, UsbLinkRefusals.unknownStream);
    }
    final queued = (_queued[stream] ?? 0) + data.length;
    if (queued > maxQueued) {
      _send(stream, UsbLinkKind.error, utf8.encode(UsbLinkRefusals.overflow));
      return _end(stream);
    }
    _queued[stream] = queued;
    _writes[stream] = (_writes[stream] ?? Future<void>.value()).then((_) async {
      if (_sockets[stream] != socket) return;
      await socket.add(data);
      _queued[stream] = (_queued[stream] ?? data.length) - data.length;
    });
  }

  void _end(int stream) {
    _opening.remove(stream);
    _writes.remove(stream)?.ignore(); // a write still queued for the ended stream is not waited for
    _queued.remove(stream);
    final socket = _sockets.remove(stream);
    if (socket != null) unawaited(socket.close());
  }

  /// One frame to the board, after the frames before it: the cable is written in order, one write at a time.
  void _send(int stream, UsbLinkKind kind, List<int> payload) {
    final bytes = UsbLinkFrame(
      stream: stream,
      kind: kind,
      payload: payload,
    ).encode();
    _pendingOut++;
    _cableOut = _cableOut.then((_) async {
      if (_stopped) return;
      try {
        await toBoard(bytes);
      } on Object catch (e, st) {
        // a cable that cannot be written is a lost cable: the link ends where it shows, not frame by frame unseen
        TraceLogger.instance.warn('devices', 'the board cable could not be written', error: e, stackTrace: st);
        unawaited(stop());
      } finally {
        _pendingOut--;
      }
    });
  }

  /// A refusal to the board, dropped when refusals already wait for the cable.
  void _refuse(int stream, String why) {
    if (_pendingOut >= maxPendingRefusals) return;
    _send(stream, UsbLinkKind.error, utf8.encode(why));
  }
}
