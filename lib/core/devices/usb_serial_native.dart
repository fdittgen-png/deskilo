// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the serial ports of a device the app runs on natively: termios through FFI on macOS and Linux, the app's own
// USB host channel on Android (usb_serial_android.dart), and the Win32 API through FFI on Windows
// (usb_serial_windows.dart, #5125).
import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;

import '../trace/trace_logger.dart';
import 'board_usb_ids.dart';
import 'usb_link_relay.dart';
import 'usb_port_info.dart';
import 'usb_serial.dart';
import 'usb_serial_android.dart';
import 'usb_serial_describe_posix.dart';
import 'usb_serial_refusal.dart';
import 'usb_serial_win32_ffi.dart';
import 'usb_serial_windows.dart';

UsbSerialPorts? usbSerialPorts() => Platform.isAndroid
    ? AndroidUsbSerialPorts.instance
    : (Platform.isMacOS || Platform.isLinux)
    ? PosixSerialPorts()
    : Platform.isWindows
    ? _windowsPorts
    : null;

/// One for the app: it knows which ports the app holds, so a second open of one is refused as in use.
final _windowsPorts = WindowsSerialPorts(Win32SerialFfi());

/// #4906 -- a plain TCP connection of this computer to the installation: the board's TLS runs inside it, end to end.
UsbLinkConnect? usbLinkConnect() =>
    (host, port) async => _TcpSocket(await Socket.connect(host, port));

class _TcpSocket implements UsbLinkSocket {
  _TcpSocket(this._socket);

  final Socket _socket;

  @override
  Stream<List<int>> get bytes => _socket;

  @override
  Future<void> add(List<int> data) async {
    _socket.add(data);
    await _socket.flush();
  }

  @override
  Future<void> close() async {
    await _socket.close();
    _socket.destroy();
  }
}

typedef _OpenC = Int32 Function(Pointer<Uint8> path, Int32 flags);
typedef _OpenD = int Function(Pointer<Uint8> path, int flags);
typedef _FdBufC = Int32 Function(Int32 fd, Pointer<Uint8> buf);
typedef _FdBufD = int Function(int fd, Pointer<Uint8> buf);
typedef _SetAttrC = Int32 Function(Int32 fd, Int32 when, Pointer<Uint8> buf);
typedef _SetAttrD = int Function(int fd, int when, Pointer<Uint8> buf);
typedef _RawC = Void Function(Pointer<Uint8> buf);
typedef _RawD = void Function(Pointer<Uint8> buf);
typedef _RwC = IntPtr Function(Int32 fd, Pointer<Uint8> buf, IntPtr n);
typedef _RwD = int Function(int fd, Pointer<Uint8> buf, int n);
// fcntl is variadic: its third argument must be passed as one (on arm64 a variadic argument goes on the stack)
typedef _FcntlC = Int32 Function(Int32 fd, Int32 cmd, VarArgs<(Int32,)> arg);
typedef _FcntlD = int Function(int fd, int cmd, int arg);
// ioctl is variadic too: its argument, a pointer, is passed as one
typedef _IoctlC = Int32 Function(Int32 fd, UnsignedLong request, VarArgs<(Pointer<Uint8>,)> arg);
typedef _IoctlD = int Function(int fd, int request, Pointer<Uint8> arg);
typedef _SpeedC = Int32 Function(Pointer<Uint8> attrs, UnsignedLong speed);
typedef _SpeedD = int Function(Pointer<Uint8> attrs, int speed);
typedef _FlockC = Int32 Function(Int32 fd, Int32 op);
typedef _FlockD = int Function(int fd, int op);
typedef _CloseC = Int32 Function(Int32 fd);
typedef _CloseD = int Function(int fd);
typedef _ErrnoC = Pointer<Int32> Function();
typedef _ErrnoD = Pointer<Int32> Function();
typedef _MallocC = Pointer<Uint8> Function(IntPtr n);
typedef _MallocD = Pointer<Uint8> Function(int n);
typedef _FreeC = Void Function(Pointer<Uint8> p);
typedef _FreeD = void Function(Pointer<Uint8> p);

/// The C library calls a serial port needs, and the constants of this platform.
@visibleForTesting
class PosixLibc {
  PosixLibc._(DynamicLibrary l)
    : _open = l.lookupFunction<_OpenC, _OpenD>('open'),
      _tcgetattr = l.lookupFunction<_FdBufC, _FdBufD>('tcgetattr'),
      _tcsetattr = l.lookupFunction<_SetAttrC, _SetAttrD>('tcsetattr'),
      _cfmakeraw = l.lookupFunction<_RawC, _RawD>('cfmakeraw'),
      _read = l.lookupFunction<_RwC, _RwD>('read'),
      _write = l.lookupFunction<_RwC, _RwD>('write'),
      _close = l.lookupFunction<_CloseC, _CloseD>('close'),
      _fcntl = l.lookupFunction<_FcntlC, _FcntlD>('fcntl'),
      _ioctl = l.lookupFunction<_IoctlC, _IoctlD>('ioctl'),
      _flock = l.lookupFunction<_FlockC, _FlockD>('flock'),
      _cfsetspeed = l.lookupFunction<_SpeedC, _SpeedD>('cfsetspeed'),
      _malloc = l.lookupFunction<_MallocC, _MallocD>('malloc'),
      _free = l.lookupFunction<_FreeC, _FreeD>('free'),
      _errno = Platform.isMacOS
          ? l.lookupFunction<_ErrnoC, _ErrnoD>('__error')
          : l.lookupFunction<_ErrnoC, _ErrnoD>('__errno_location');

  static final PosixLibc instance = PosixLibc._(DynamicLibrary.process());

  final _OpenD _open;
  final _FdBufD _tcgetattr;
  final _SetAttrD _tcsetattr;
  final _RawD _cfmakeraw;
  final _RwD _read;
  final _RwD _write;
  final _CloseD _close;
  final _FcntlD _fcntl;
  final _IoctlD _ioctl;
  final _FlockD _flock;
  final _SpeedD _cfsetspeed;
  final _MallocD _malloc;
  final _FreeD _free;
  final _ErrnoD _errno;

  int open(Pointer<Uint8> path, int flags) => _open(path, flags);
  int tcgetattr(int fd, Pointer<Uint8> attrs) => _tcgetattr(fd, attrs);
  int tcsetattr(int fd, int when, Pointer<Uint8> attrs) =>
      _tcsetattr(fd, when, attrs);
  void cfmakeraw(Pointer<Uint8> attrs) => _cfmakeraw(attrs);
  int read(int fd, Pointer<Uint8> buf, int n) => _read(fd, buf, n);
  int write(int fd, Pointer<Uint8> buf, int n) => _write(fd, buf, n);
  int close(int fd) => _close(fd);
  Pointer<Uint8> malloc(int n) => _malloc(n);
  void free(Pointer<Uint8> p) => _free(p);
  int get errno => _errno().value;

  /// The given descriptor made raw (`cfmakeraw`): no byte translated, echoed or taken as a signal. False when refused.
  bool makeRaw(int fd) {
    final attrs = malloc(256); // larger than termios on macOS and Linux: only the C library reads its fields
    try {
      if (tcgetattr(fd, attrs) != 0) return false;
      cfmakeraw(attrs);
      return tcsetattr(fd, 0, attrs) == 0;
    } finally {
      free(attrs);
    }
  }

  /// The descriptor made non-blocking (`O_NONBLOCK` through `F_GETFL`/`F_SETFL`): a read with nothing to read returns at
  /// once instead of holding the isolate. False when refused.
  bool makeNonBlocking(int fd) {
    final flags = _fcntl(fd, 3, 0);
    if (flags < 0 || _fcntl(fd, 4, flags | _nonBlock) < 0) return false;
    // read back: a read on a blocking descriptor would hold the isolate, where no timeout can end it
    return (_fcntl(fd, 3, 0) & _nonBlock) != 0;
  }

  /// #4466 -- sets ([on]) or clears the modem lines [bits] (`TIOCMBIS`/`TIOCMBIC`). False when refused.
  bool modemBits(int fd, int bits, {required bool on}) {
    final arg = malloc(8);
    try {
      arg.cast<Int32>().value = bits;
      final request = Platform.isMacOS ? (on ? 0x8004746c : 0x8004746b) : (on ? 0x5416 : 0x5417);
      return _ioctl(fd, request, arg) == 0;
    } finally {
      free(arg);
    }
  }

  /// #5125 -- holds the port for this app alone: an exclusive lock no other program that asks for one gets
  /// (`flock(LOCK_EX | LOCK_NB)`), and `TIOCEXCL`, so no other program opens it while the app holds it. The errno of a
  /// refusal; 0 when held.
  int holdAlone(int fd) {
    if (_flock(fd, 2 | 4) != 0) return errno;
    final request = Platform.isMacOS ? 0x2000740d : 0x540c;
    return _ioctl(fd, request, nullptr) == 0 ? 0 : errno;
  }

  /// #5125 -- lets go of what [holdAlone] took, before the port closes: `TIOCNXCL` and the lock. Linux keeps a pseudo-
  /// terminal's exclusive mode after its last close while its other end is open, so a port closed while still exclusive
  /// would refuse this app's own next open (EBUSY). Best effort: the close that follows releases the lock in any case.
  void letGo(int fd) {
    _ioctl(fd, Platform.isMacOS ? 0x2000740e : 0x540d, nullptr);
    _flock(fd, 8);
  }

  /// #5125 -- what an errno of opening a port means to the person: held elsewhere, refused by the computer, or gone.
  UsbSerialProblem problemOf(int errno) => switch (errno) {
    16 => UsbSerialProblem.inUse, // EBUSY: another program holds it alone
    1 || 13 => UsbSerialProblem.accessDenied, // EPERM, EACCES
    2 || 6 || 19 => UsbSerialProblem.gone, // ENOENT, ENXIO, ENODEV
    _ when errno == again => UsbSerialProblem.inUse, // EWOULDBLOCK on the lock: another program holds it
    _ => UsbSerialProblem.failed,
  };

  /// `TIOCM_DTR` and `TIOCM_RTS`, the same on macOS and Linux.
  static const int dtrBit = 0x002, rtsBit = 0x004;

  /// #4466 -- the port's speed. macOS takes any speed through `IOSSIOSPEED`; Linux one of its `B` constants. False when
  /// refused or not one Linux names.
  bool setSpeed(int fd, int baud) {
    if (Platform.isMacOS) {
      final arg = malloc(8);
      try {
        arg.cast<Uint64>().value = baud;
        return _ioctl(fd, 0x80085402, arg) == 0;
      } finally {
        free(arg);
      }
    }
    final code = const {9600: 0x000d, 19200: 0x000e, 38400: 0x000f, 57600: 0x1001, 115200: 0x1002, 230400: 0x1003, 460800: 0x1004, 921600: 0x1007}[baud];
    if (code == null) return false;
    final attrs = malloc(256);
    try {
      return tcgetattr(fd, attrs) == 0 && _cfsetspeed(attrs, code) == 0 && tcsetattr(fd, 0, attrs) == 0;
    } finally {
      free(attrs);
    }
  }

  int get _nonBlock => Platform.isMacOS ? 0x0004 : 0x800;

  /// `O_RDWR | O_NOCTTY | O_NONBLOCK`, as this platform spells them.
  int get openFlags =>
      Platform.isMacOS ? 0x0002 | 0x20000 | 0x0004 : 0x0002 | 0x100 | 0x800;

  /// `EAGAIN`: nothing to read now.
  int get again => Platform.isMacOS ? 35 : 11;

  /// A C string of [s], to be freed with [free].
  Pointer<Uint8> cString(String s) {
    final bytes = Uint8List.fromList([...s.codeUnits, 0]);
    final p = malloc(bytes.length);
    p.asTypedList(bytes.length).setAll(0, bytes);
    return p;
  }
}

/// The ports of macOS (`/dev/cu.usbmodem*`, `/dev/cu.usbserial*`) and Linux (`/dev/ttyACM*`, `/dev/ttyUSB*`).
@visibleForTesting
class PosixSerialPorts implements UsbSerialPorts, UsbSerialDescribe {
  @override
  List<String> list() {
    final names = Platform.isMacOS
        ? (String n) =>
              n.startsWith('cu.usbmodem') || n.startsWith('cu.usbserial')
        : (String n) => n.startsWith('ttyACM') || n.startsWith('ttyUSB');
    try {
      return [
        for (final e in Directory('/dev').listSync())
          if (names(e.uri.pathSegments.last)) e.path,
      ]..sort();
    } on FileSystemException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the serial ports cannot be listed', error: e, stackTrace: st);
      return const [];
    }
  }

  @override
  UsbSerialPort open(String path) => PosixSerialPort.open(path);

  @override
  List<UsbPortInfo> describe() {
    final paths = list();
    final ids = posixPortIds(paths);
    return [
      for (final p in paths)
        switch (ids[p]) {
          final i? => UsbPortInfo(
            path: p,
            vendorId: i.vendorId,
            productId: i.productId,
            boards: boardUsbMatches(i.vendorId, i.productId),
          ),
          null => UsbPortInfo(path: p),
        },
    ];
  }
}

/// One port opened raw: termios' `cfmakeraw`, so no byte is translated, echoed or taken as a signal.
@visibleForTesting
class PosixSerialPort implements UsbSerialPort, UsbSerialLines {
  PosixSerialPort._(this.path, this._fd) {
    _poll = Timer.periodic(const Duration(milliseconds: 10), (_) => _drain());
  }

  /// Opens [path] raw, non-blocking and for this app alone; throws [UsbSerialRefused] when it cannot: another program
  /// holds it, the computer refuses it, or it is not there.
  factory PosixSerialPort.open(String path) {
    final c = PosixLibc.instance;
    final p = c.cString(path);
    final fd = c.open(p, c.openFlags);
    c.free(p);
    if (fd < 0) {
      final errno = c.errno;
      throw UsbSerialRefused(path, c.problemOf(errno), code: errno);
    }
    final held = c.holdAlone(fd);
    if (held != 0) {
      c.close(fd);
      throw UsbSerialRefused(path, c.problemOf(held), code: held);
    }
    if (!c.makeRaw(fd)) {
      final errno = c.errno;
      c
        ..letGo(fd)
        ..close(fd);
      throw FileSystemException('raw mode refused (errno $errno)', path);
    }
    return PosixSerialPort._(path, fd);
  }

  /// Wraps an already open descriptor (the tests' pseudo-terminal), made raw by its opener; made non-blocking here, or
  /// a read with nothing to read would hold the isolate.
  @visibleForTesting
  PosixSerialPort.ofDescriptor(this.path, this._fd) {
    if (!PosixLibc.instance.makeNonBlocking(_fd)) {
      throw FileSystemException('the descriptor stays blocking', path);
    }
    _poll = Timer.periodic(const Duration(milliseconds: 10), (_) => _drain());
  }

  @override
  final String path;
  int _fd;
  late final Timer _poll;
  final _bytes = StreamController<List<int>>();
  static const _chunk = 4096;

  @override
  Stream<List<int>> get bytes => _bytes.stream;

  void _drain() {
    if (_fd < 0) return;
    final c = PosixLibc.instance;
    final buf = c.malloc(_chunk);
    try {
      for (;;) {
        final n = c.read(_fd, buf, _chunk);
        if (n > 0) {
          _bytes.add(Uint8List.fromList(buf.asTypedList(n)));
          continue;
        }
        // nothing now: wait for the next tick; the end of the port (0, or an error other than EAGAIN): the cable is gone
        if (n < 0 && c.errno == c.again) return;
        unawaited(close());
        return;
      }
    } finally {
      c.free(buf);
    }
  }

  /// #4466 -- the control lines: what puts an ESP32 in its download mode and restarts it.
  @override
  void setSignals({required bool dtr, required bool rts}) {
    if (_fd < 0) throw StateError('the port is closed');
    final c = PosixLibc.instance;
    if (!c.modemBits(_fd, PosixLibc.dtrBit, on: dtr) || !c.modemBits(_fd, PosixLibc.rtsBit, on: rts)) {
      throw FileSystemException('the control lines cannot be set (errno ${c.errno})', path);
    }
  }

  /// #4466 -- the port's speed.
  @override
  void setBaudRate(int baud) {
    if (_fd < 0) throw StateError('the port is closed');
    final c = PosixLibc.instance;
    if (!c.setSpeed(_fd, baud)) throw FileSystemException('the speed $baud cannot be set (errno ${c.errno})', path);
  }

  @override
  void write(List<int> data) {
    if (_fd < 0) throw StateError('the port is closed');
    final c = PosixLibc.instance;
    final buf = c.malloc(data.length);
    try {
      buf.asTypedList(data.length).setAll(0, data);
      var sent = 0;
      while (sent < data.length) {
        final n = c.write(_fd, buf + sent, data.length - sent);
        if (n > 0) {
          sent += n;
        } else if (n < 0 && c.errno != c.again) {
          throw FileSystemException(
            'the board cannot be written to (errno ${c.errno})',
            path,
          );
        }
      }
    } finally {
      c.free(buf);
    }
  }

  @override
  Future<void> close() async {
    if (_fd < 0) return;
    _poll.cancel();
    PosixLibc.instance.letGo(_fd);
    PosixLibc.instance.close(_fd);
    _fd = -1;
    // not awaited: a stream nobody listened to never delivers its end, and closing the port must not wait for it
    unawaited(_bytes.close());
  }
}
