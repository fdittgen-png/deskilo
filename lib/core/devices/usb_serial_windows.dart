// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- the serial ports of a Windows computer, behind the same interfaces as termios on macOS and Linux
// (usb_serial.dart): what the board installer (#4466) and the USB link relay (#4906) open. Everything the port decides
// is here, in plain Dart, so it is proven on any computer against a fake of the system: which ports there are and which
// board each may be (USB vendor and product ids, board_usb_ids.dart), the device control block that sets the speed and
// the lines, the control lines through EscapeCommFunction, writes counted to their last byte, reads that never wait,
// and each system error as the refusal the person can act on. The calls themselves are one thin seam
// ([Win32SerialApi]), made through dart:ffi on Windows (usb_serial_win32_ffi.dart): no native build, no plugin.
import 'dart:async';
import 'dart:typed_data';

import 'package:meta/meta.dart' show immutable, visibleForTesting;

import '../trace/trace_logger.dart';
import 'board_usb_ids.dart';
import 'usb_port_info.dart';
import 'usb_serial.dart';
import 'usb_serial_refusal.dart';

/// A USB device Windows has now: its instance id (`USB\VID_1A86&PID_7523\5&2A...`), the port it was given (none
/// without its driver), and its problem number in the device manager (0: none).
@immutable
class Win32UsbDevice {
  const Win32UsbDevice(this.instanceId, {this.portName, this.problem = 0});

  final String instanceId;
  final String? portName;
  final int problem;
}

/// The Win32 calls a serial port needs, each answering the system's error number (0: done). On Windows they are
/// dart:ffi calls (usb_serial_win32_ffi.dart); a test gives a fake.
abstract interface class Win32SerialApi {
  /// The ports present now (`HARDWARE\DEVICEMAP\SERIALCOMM`).
  List<String> comPorts();

  /// The USB devices present now.
  List<Win32UsbDevice> usbDevices();

  /// `CreateFileW(\\.\[port])` for reading and writing, not shared.
  ({int handle, int error}) open(String port);

  /// `GetCommState`: the port's device control block, as its bytes.
  ({Uint8List dcb, int error}) getCommState(int handle);

  /// `SetCommState` with [dcb].
  int setCommState(int handle, Uint8List dcb);

  /// `SetCommTimeouts` with the five values of a `COMMTIMEOUTS`, in its order.
  int setCommTimeouts(int handle, List<int> timeouts);

  /// `EscapeCommFunction` with [function] (`SETDTR` and the like).
  int escape(int handle, int function);

  /// `ReadFile` of at most [max] bytes; returns at once with what has arrived.
  ({Uint8List bytes, int error}) read(int handle, int max);

  /// `WriteFile`: how many bytes went before the write's time ran out.
  ({int written, int error}) write(int handle, Uint8List data);

  void close(int handle);
}

/// Win32 error numbers (winerror.h) and device problem numbers (cfg.h) the port reads.
abstract final class _Win32 {
  static const accessDenied = 5, sharingViolation = 32, busy = 170;
  static const policyDisabled = 1260, privilegeNotHeld = 1314;
  static const fileNotFound = 2, pathNotFound = 3, invalidHandle = 6, badCommand = 22, genFailure = 31;
  static const noSuchDevice = 433, operationAborted = 995, deviceNotConnected = 1167;

  // device manager problems: no driver installed (CM_PROB_NOT_CONFIGURED, _REINSTALL, _FAILED_INSTALL); switched off
  // (CM_PROB_DISABLED, _HARDWARE_DISABLED)
  static const driverMissing = {1, 18, 28}, disabled = {22, 29};

  // EscapeCommFunction
  static const setRts = 3, clrRts = 4, setDtr = 5, clrDtr = 6;

  /// A `ReadIntervalTimeout` of MAXDWORD with no total: a read returns at once with what has arrived.
  static const maxDword = 0xffffffff;
}

/// The problem a system error number means.
UsbSerialProblem _problemOf(int error) => switch (error) {
  // Windows answers a port another program holds with access denied: its ports are never shared
  _Win32.accessDenied || _Win32.sharingViolation || _Win32.busy => UsbSerialProblem.inUse,
  _Win32.policyDisabled || _Win32.privilegeNotHeld => UsbSerialProblem.accessDenied,
  _Win32.fileNotFound ||
  _Win32.pathNotFound ||
  _Win32.invalidHandle ||
  _Win32.badCommand ||
  _Win32.genFailure ||
  _Win32.noSuchDevice ||
  _Win32.operationAborted ||
  _Win32.deviceNotConnected => UsbSerialProblem.gone,
  _ => UsbSerialProblem.failed,
};

final _usbIds = RegExp(r'VID_([0-9A-F]{4})[&+]PID_([0-9A-F]{4})', caseSensitive: false);

/// `COM4` from `COM4`, `com4` or `\\.\COM4`.
String _portName(String path) => (path.startsWith(r'\\.\') ? path.substring(4) : path).toUpperCase();

int _portNumber(String name) => int.tryParse(name.replaceFirst(RegExp('^COM', caseSensitive: false), '')) ?? 1 << 20;

/// This Windows computer's serial ports.
class WindowsSerialPorts implements UsbSerialPorts, UsbSerialDescribe {
  WindowsSerialPorts(this._api, {this.writeTimeout = _writeTimeout});

  /// A board takes its bytes at once while it runs: two seconds without a byte taken is a board that stopped.
  static const _writeTimeout = Duration(seconds: 2);

  final Win32SerialApi _api;

  /// How long one write may wait for the board to take its bytes before it is refused as [UsbSerialProblem.timedOut].
  final Duration writeTimeout;

  /// The ports this app holds open: a second open of one is refused at once, as Windows would.
  final Set<String> _held = {};

  @override
  List<String> list() {
    try {
      return {for (final p in _api.comPorts()) _portName(p)}.toList()
        ..sort((a, b) => _portNumber(a).compareTo(_portNumber(b)));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'the serial ports cannot be listed', error: e, stackTrace: st);
      return const [];
    }
  }

  /// Every port with the board it may be, and every known board plugged in whose driver is missing (it has no port
  /// yet): what lets the person tell a board's flash port from its own USB before opening either.
  @override
  List<UsbPortInfo> describe() {
    final devices = _devices();
    UsbPortInfo info(Win32UsbDevice? d, String? path) {
      final ids = d == null ? null : _usbIds.firstMatch(d.instanceId);
      final vid = ids == null ? null : int.parse(ids.group(1)!, radix: 16);
      final pid = ids == null ? null : int.parse(ids.group(2)!, radix: 16);
      return UsbPortInfo(
        path: path,
        vendorId: vid,
        productId: pid,
        boards: vid == null || pid == null ? const [] : boardUsbMatches(vid, pid),
        problem: d == null ? null : _deviceProblem(d),
      );
    }

    final ports = list();
    return [
      for (final p in ports)
        info(devices.where((d) => d.portName != null && _portName(d.portName!) == p).firstOrNull, p),
      for (final d in devices)
        if (d.portName == null && _driverMissing(d)) info(d, null),
    ];
  }

  @override
  UsbSerialPort open(String path) {
    final name = _portName(path);
    if (_held.contains(name)) throw UsbSerialRefused(name, UsbSerialProblem.inUse);
    final opened = _api.open(name);
    if (opened.error != 0 || opened.handle == -1) {
      throw UsbSerialRefused(name, _openProblem(name, opened.error), code: opened.error);
    }
    final handle = opened.handle;
    try {
      // the speed it has, 8 data bits, no parity, one stop bit, no flow control, DTR and RTS released: a running board
      // is not restarted by being opened
      final timeouts = [_Win32.maxDword, 0, 0, 0, writeTimeout.inMilliseconds];
      var error = _setState(handle, dtr: false, rts: false);
      if (error == 0) error = _api.setCommTimeouts(handle, timeouts);
      if (error != 0) throw UsbSerialRefused(name, _problemOf(error), code: error);
    } on Object {
      _api.close(handle);
      rethrow;
    }
    _held.add(name);
    return WindowsSerialPort._(this, name, handle);
  }

  List<Win32UsbDevice> _devices() {
    try {
      return _api.usbDevices();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'the USB devices cannot be listed', error: e, stackTrace: st);
      return const [];
    }
  }

  static bool _driverMissing(Win32UsbDevice d) {
    if (!_Win32.driverMissing.contains(d.problem)) return false;
    final ids = _usbIds.firstMatch(d.instanceId);
    return ids != null &&
        boardUsbMatches(int.parse(ids.group(1)!, radix: 16), int.parse(ids.group(2)!, radix: 16)).isNotEmpty;
  }

  static UsbSerialProblem? _deviceProblem(Win32UsbDevice d) => _Win32.disabled.contains(d.problem)
      ? UsbSerialProblem.accessDenied
      : _Win32.driverMissing.contains(d.problem)
      ? UsbSerialProblem.driverMissing
      : null;

  /// Why [name] did not open: a port that is not there is a missing driver when a known board is plugged in without
  /// one, switched off when its device is.
  UsbSerialProblem _openProblem(String name, int error) {
    final problem = _problemOf(error);
    if (problem != UsbSerialProblem.gone) return problem;
    final devices = _devices();
    final own = devices.where((d) => d.portName != null && _portName(d.portName!) == name).firstOrNull;
    if (own != null && _Win32.disabled.contains(own.problem)) return UsbSerialProblem.accessDenied;
    return devices.any(_driverMissing) ? UsbSerialProblem.driverMissing : UsbSerialProblem.gone;
  }

  /// Sets the port's device control block: [baud] (or the speed it has), 8N1, binary, no flow control, the lines as
  /// [dtr] and [rts] say (a new block sets them again: keeping them as they are is what keeps a speed change from
  /// restarting the board). The system's error number; 0: set.
  int _setState(int handle, {int? baud, required bool dtr, required bool rts}) {
    final got = _api.getCommState(handle);
    if (got.error != 0) return got.error;
    if (got.dcb.length < _dcbSize) return _badBlock;
    final dcb = Uint8List.fromList(got.dcb);
    final view = ByteData.sublistView(dcb);
    if (baud != null) view.setUint32(4, baud, Endian.little);
    // fBinary (bit 0); fDtrControl (bits 4-5) and fRtsControl (bits 12-13): 1 = on, 0 = off; every flow control off
    view.setUint32(8, 1 | (dtr ? 1 : 0) << 4 | (rts ? 1 : 0) << 12, Endian.little);
    dcb[18] = 8; // ByteSize
    dcb[19] = 0; // NOPARITY
    dcb[20] = 0; // ONESTOPBIT
    return _api.setCommState(handle, dcb);
  }

  /// A block shorter than a DCB, or a speed not taken: no system error, refused as [UsbSerialProblem.failed].
  static const _badBlock = -1;

  /// `sizeof(DCB)`.
  static const _dcbSize = 28;
}

/// One open port of a Windows computer.
@visibleForTesting
class WindowsSerialPort implements UsbSerialPort, UsbSerialLines {
  WindowsSerialPort._(this._ports, this.path, this._handle) {
    _poll = Timer.periodic(const Duration(milliseconds: 10), (_) => _drain());
  }

  final WindowsSerialPorts _ports;

  @override
  final String path;
  int _handle;
  late final Timer _poll;
  final _bytes = StreamController<List<int>>();
  bool _dtr = false, _rts = false;

  /// Why the port ended by itself (the cable pulled, the board renumbered); null while it is open or closed by its owner.
  UsbSerialRefused? _lost;
  static const _chunk = 4096;

  Win32SerialApi get _api => _ports._api;

  @override
  Stream<List<int>> get bytes => _bytes.stream;

  void _drain() {
    if (_handle == -1) return;
    for (;;) {
      final got = _api.read(_handle, _chunk);
      if (got.error != 0) return _vanish(got.error);
      // nothing now: the read returned at once; the next tick reads again
      if (got.bytes.isEmpty) return;
      _bytes.add(got.bytes);
    }
  }

  /// The port went away under the app: its stream ends, and every later use says so.
  void _vanish(int error) {
    TraceLogger.instance.warn('devices', 'the serial port $path ended (Win32 error $error)');
    _lost = UsbSerialRefused(path, UsbSerialProblem.gone, code: error);
    unawaited(close());
  }

  void _open() {
    if (_lost case final lost?) throw lost;
    if (_handle == -1) throw StateError('the port is closed');
  }

  /// The refusal of [error] on this open port: the errors of a device that went away (access denied among them, as
  /// Windows answers a handle whose device was pulled) end it.
  UsbSerialRefused _refusal(int error) {
    if (error != _badBlock && const {UsbSerialProblem.gone, UsbSerialProblem.inUse}.contains(_problemOf(error))) {
      _vanish(error);
      return _lost!;
    }
    return UsbSerialRefused(path, UsbSerialProblem.failed, code: error);
  }

  static const _badBlock = WindowsSerialPorts._badBlock;

  /// #4466 -- the control lines, each through EscapeCommFunction: what restarts an ESP32 into its loader.
  @override
  void setSignals({required bool dtr, required bool rts}) {
    _open();
    final dtrError = _api.escape(_handle, dtr ? _Win32.setDtr : _Win32.clrDtr);
    if (dtrError != 0) throw _refusal(dtrError);
    final rtsError = _api.escape(_handle, rts ? _Win32.setRts : _Win32.clrRts);
    if (rtsError != 0) throw _refusal(rtsError);
    _dtr = dtr;
    _rts = rts;
  }

  /// #4466 -- the port's speed, read back: a driver that does not take a speed is refused, not trusted.
  @override
  void setBaudRate(int baud) {
    _open();
    final error = _ports._setState(_handle, baud: baud, dtr: _dtr, rts: _rts);
    if (error != 0) throw _refusal(error);
    final back = _api.getCommState(_handle);
    if (back.error != 0) throw _refusal(back.error);
    if (back.dcb.length < WindowsSerialPorts._dcbSize ||
        ByteData.sublistView(back.dcb).getUint32(4, Endian.little) != baud) {
      throw _refusal(_badBlock);
    }
  }

  /// Writes every byte of [data], or refuses: a write the board stops taking ends as [UsbSerialProblem.timedOut].
  @override
  void write(List<int> data) {
    _open();
    final all = Uint8List.fromList(data);
    var sent = 0;
    while (sent < all.length) {
      final r = _api.write(_handle, Uint8List.sublistView(all, sent));
      if (r.error != 0) throw _refusal(r.error);
      if (r.written <= 0) throw UsbSerialRefused(path, UsbSerialProblem.timedOut);
      sent += r.written;
    }
  }

  @override
  Future<void> close() async {
    if (_handle == -1) return;
    _poll.cancel();
    _api.close(_handle);
    _handle = -1;
    _ports._held.remove(path);
    // not awaited: a stream nobody listened to never delivers its end
    unawaited(_bytes.close());
  }
}
