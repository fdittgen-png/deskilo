// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the board ports of an Android phone or tablet with USB host: the app's own channel to Android's USB host API
// (android/app/.../UsbSerialHost.kt), no plugin. A port is listed as soon as its board is plugged in, opens only once
// the person allowed it, and ends when its cable is pulled. The phone relays the board's bytes as they are, exactly as a
// computer does; it never reads them.
//
// Bounded on this side too: the bytes held for a reader that does not take them, and the bytes being written, each
// have a ceiling past which the port ends (as a pulled cable) or the write is refused.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../trace/trace_logger.dart';
import 'usb_serial.dart';

/// The channel names the Android side answers on.
@visibleForTesting
abstract final class UsbSerialChannels {
  static const methods = 'deskilo/usb_serial';
  static const devices = 'deskilo/usb_serial/devices';
  static const bytes = 'deskilo/usb_serial/bytes';
}

class AndroidUsbSerialPorts implements UsbSerialPorts, UsbSerialAccess {
  @visibleForTesting
  AndroidUsbSerialPorts();

  /// The one set of ports of this device: the channels are one per app.
  static final AndroidUsbSerialPorts instance = AndroidUsbSerialPorts();

  final _methods = const MethodChannel(UsbSerialChannels.methods);
  final _changes = StreamController<void>.broadcast();
  final _open = <String, AndroidUsbSerialPort>{};
  List<String> _paths = const [];
  StreamSubscription<Object?>? _devices;
  StreamSubscription<Object?>? _bytes;

  /// The ports known now. The first call starts watching them: Android sends the list at once, then on every plug.
  @override
  List<String> list() {
    _devices ??= const EventChannel(UsbSerialChannels.devices).receiveBroadcastStream().listen(
      (event) {
        _paths = [
          if (event is List)
            for (final p in event)
              if (p is String) p,
        ];
        _changes.add(null);
      },
      onError: (Object e, StackTrace st) =>
          TraceLogger.instance.warn('devices', 'the USB ports cannot be watched', error: e, stackTrace: st),
    );
    return _paths;
  }

  @override
  Stream<void> get changes {
    list();
    return _changes.stream;
  }

  @override
  Future<UsbSerialAccessResult> request(String path) async {
    try {
      final answer = await _methods.invokeMethod<String>('request', {'path': path});
      return switch (answer) {
        'granted' => UsbSerialAccessResult.granted,
        'refused' => UsbSerialAccessResult.refused,
        _ => UsbSerialAccessResult.failed,
      };
    } on PlatformException catch (e, st) {
      TraceLogger.instance.warn('devices', 'a USB port could not be asked for', error: e, stackTrace: st);
      return UsbSerialAccessResult.failed;
    } on MissingPluginException catch (e, st) {
      TraceLogger.instance.warn('devices', 'this build has no USB host channel', error: e, stackTrace: st);
      return UsbSerialAccessResult.failed;
    }
  }

  /// The port [path], allowed and opened by [request] before; its bytes flow once it is returned.
  @override
  UsbSerialPort open(String path) {
    if (_open.containsKey(path)) throw StateError('the port $path is already open');
    _bytes ??= const EventChannel(UsbSerialChannels.bytes).receiveBroadcastStream().listen(
      _take,
      onError: (Object e, StackTrace st) =>
          TraceLogger.instance.warn('devices', 'the USB bytes stopped', error: e, stackTrace: st),
    );
    final port = AndroidUsbSerialPort._(path, _methods, () => _open.remove(path));
    _open[path] = port;
    // read only once the port is here to take the bytes: the first ones carry the board's hello
    unawaited(
      _methods.invokeMethod<void>('start', {'path': path}).catchError((Object e, StackTrace st) {
        TraceLogger.instance.warn('devices', 'a USB port could not be read', error: e, stackTrace: st);
        unawaited(port.close());
      }),
    );
    return port;
  }

  /// An event of the bytes channel: `{path, bytes}` as they arrive, `{path, end: true}` when the port ended.
  void _take(Object? event) {
    switch (event) {
      case {'path': final String path, 'bytes': final Uint8List bytes}:
        _open[path]?._take(bytes);
      case {'path': final String path, 'end': true}:
        _open[path]?._ended();
    }
  }
}

/// One board port of this device, opened through the channel.
@visibleForTesting
class AndroidUsbSerialPort implements UsbSerialPort {
  AndroidUsbSerialPort._(this.path, this._methods, this._forget) {
    _bytes = StreamController<List<int>>(onListen: _release, onResume: _release);
  }

  /// The bytes held while nobody takes them, past which the port ends: a reader that stopped is a lost cable.
  static const maxHeld = 256 * 1024;

  /// The bytes being written at once, past which a write is refused.
  static const maxWriting = 64 * 1024;

  @override
  final String path;
  final MethodChannel _methods;
  final void Function() _forget;
  late final StreamController<List<int>> _bytes;
  int _held = 0;
  int _writing = 0;
  bool _closed = false;

  @override
  Stream<List<int>> get bytes => _bytes.stream;

  /// The bytes held for the reader now.
  @visibleForTesting
  int get held => _held;

  void _release() => _held = 0;

  void _take(Uint8List data) {
    if (_closed) return;
    if (!_bytes.hasListener || _bytes.isPaused) {
      _held += data.length;
      if (_held > maxHeld) {
        TraceLogger.instance.warn('devices', 'a USB port held more than its bound for a reader that took nothing');
        unawaited(close());
        return;
      }
    }
    _bytes.add(data);
  }

  void _ended() {
    unawaited(close());
  }

  /// Written when the returned future completes: the relay writes the next frame only then.
  @override
  Future<void> write(List<int> data) async {
    if (_closed) throw StateError('the port is closed');
    if (_writing + data.length > maxWriting) {
      throw StateError('writes to the board wait beyond their bound');
    }
    _writing += data.length;
    try {
      await _methods.invokeMethod<void>('write', {'path': path, 'bytes': Uint8List.fromList(data)});
    } finally {
      _writing -= data.length;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _forget();
    // not awaited: a stream nobody listened to never delivers its end, and closing the port must not wait for it
    unawaited(_bytes.close());
    try {
      await _methods.invokeMethod<void>('close', {'path': path});
    } on PlatformException catch (e, st) {
      TraceLogger.instance.warn('devices', 'a USB port could not be closed', error: e, stackTrace: st);
    } on MissingPluginException catch (e, st) {
      TraceLogger.instance.warn('devices', 'this build has no USB host channel', error: e, stackTrace: st);
    }
  }
}
