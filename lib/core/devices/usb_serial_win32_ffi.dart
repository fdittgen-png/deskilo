// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- the Win32 calls of the Windows serial port (usb_serial_windows.dart), made through dart:ffi on the system's
// own libraries (kernel32, advapi32, cfgmgr32): no plugin and no native build. Each call is passed through as it is and
// answers the system's error number; what they mean is decided in usb_serial_windows.dart, where a fake proves it.
//
// Not `serial_port_win32` (named on #4906 on 11 Dec): it keeps one port object per name for the whole process, so a
// second open of a port gets the first one's handle instead of Windows' refusal; it folds the error of a failed open into
// the text of a plain Exception; it discards EscapeCommFunction's answer, so a control line that was not set goes
// unseen; and its reads wait up to 60 s. The calls it makes are these few, made here directly.
import 'dart:ffi';
import 'dart:typed_data';

import 'usb_serial_windows.dart';

typedef _CreateFileC = IntPtr Function(
  Pointer<Uint16> name,
  Uint32 access,
  Uint32 share,
  Pointer<Void> sa,
  Uint32 how,
  Uint32 flags,
  IntPtr t,
);
typedef _CreateFileD = int Function(
  Pointer<Uint16> name,
  int access,
  int share,
  Pointer<Void> sa,
  int how,
  int flags,
  int t,
);
typedef _HandleC = Int32 Function(IntPtr h);
typedef _HandleD = int Function(int h);
typedef _HandleBufC = Int32 Function(IntPtr h, Pointer<Uint8> buf);
typedef _HandleBufD = int Function(int h, Pointer<Uint8> buf);
typedef _EscapeC = Int32 Function(IntPtr h, Uint32 f);
typedef _EscapeD = int Function(int h, int f);
typedef _RwC = Int32 Function(IntPtr h, Pointer<Uint8> buf, Uint32 n, Pointer<Uint32> done, Pointer<Void> overlapped);
typedef _RwD = int Function(int h, Pointer<Uint8> buf, int n, Pointer<Uint32> done, Pointer<Void> overlapped);
typedef _LastErrorC = Uint32 Function();
typedef _LastErrorD = int Function();
typedef _AllocC = Pointer<Uint8> Function(Uint32 flags, IntPtr n);
typedef _AllocD = Pointer<Uint8> Function(int flags, int n);
typedef _FreeC = Pointer<Void> Function(Pointer<Uint8> p);
typedef _FreeD = Pointer<Void> Function(Pointer<Uint8> p);
typedef _RegOpenC = Int32 Function(IntPtr key, Pointer<Uint16> sub, Uint32 options, Uint32 sam, Pointer<IntPtr> out);
typedef _RegOpenD = int Function(int key, Pointer<Uint16> sub, int options, int sam, Pointer<IntPtr> out);
typedef _RegEnumKeyC = Int32 Function(
  IntPtr key,
  Uint32 i,
  Pointer<Uint16> name,
  Pointer<Uint32> len,
  Pointer<Void> r,
  Pointer<Void> c,
  Pointer<Void> cl,
  Pointer<Void> t,
);
typedef _RegEnumKeyD = int Function(
  int key,
  int i,
  Pointer<Uint16> name,
  Pointer<Uint32> len,
  Pointer<Void> r,
  Pointer<Void> c,
  Pointer<Void> cl,
  Pointer<Void> t,
);
typedef _RegEnumValueC = Int32 Function(
  IntPtr key,
  Uint32 i,
  Pointer<Uint16> name,
  Pointer<Uint32> len,
  Pointer<Void> r,
  Pointer<Uint32> type,
  Pointer<Uint8> data,
  Pointer<Uint32> dataLen,
);
typedef _RegEnumValueD = int Function(
  int key,
  int i,
  Pointer<Uint16> name,
  Pointer<Uint32> len,
  Pointer<Void> r,
  Pointer<Uint32> type,
  Pointer<Uint8> data,
  Pointer<Uint32> dataLen,
);
typedef _RegQueryC = Int32 Function(
  IntPtr key,
  Pointer<Uint16> name,
  Pointer<Void> r,
  Pointer<Uint32> type,
  Pointer<Uint8> data,
  Pointer<Uint32> dataLen,
);
typedef _RegQueryD = int Function(
  int key,
  Pointer<Uint16> name,
  Pointer<Void> r,
  Pointer<Uint32> type,
  Pointer<Uint8> data,
  Pointer<Uint32> dataLen,
);
typedef _LocateC = Uint32 Function(Pointer<Uint32> devInst, Pointer<Uint16> id, Uint32 flags);
typedef _LocateD = int Function(Pointer<Uint32> devInst, Pointer<Uint16> id, int flags);
typedef _StatusC = Uint32 Function(Pointer<Uint32> status, Pointer<Uint32> problem, Uint32 devInst, Uint32 flags);
typedef _StatusD = int Function(Pointer<Uint32> status, Pointer<Uint32> problem, int devInst, int flags);

/// The Win32 serial calls through dart:ffi. Built on Windows only (usb_serial_native.dart).
class Win32SerialFfi implements Win32SerialApi {
  Win32SerialFfi()
    : this._(
        DynamicLibrary.open('kernel32.dll'),
        DynamicLibrary.open('advapi32.dll'),
        DynamicLibrary.open('cfgmgr32.dll'),
      );

  // leaf calls: no Dart runs between a call and GetLastError, so the error read is that call's
  Win32SerialFfi._(DynamicLibrary k, DynamicLibrary a, DynamicLibrary c)
    : _createFile = k.lookupFunction<_CreateFileC, _CreateFileD>('CreateFileW', isLeaf: true),
      _closeHandle = k.lookupFunction<_HandleC, _HandleD>('CloseHandle', isLeaf: true),
      _getCommState = k.lookupFunction<_HandleBufC, _HandleBufD>('GetCommState', isLeaf: true),
      _setCommState = k.lookupFunction<_HandleBufC, _HandleBufD>('SetCommState', isLeaf: true),
      _setCommTimeouts = k.lookupFunction<_HandleBufC, _HandleBufD>('SetCommTimeouts', isLeaf: true),
      _escape = k.lookupFunction<_EscapeC, _EscapeD>('EscapeCommFunction', isLeaf: true),
      _readFile = k.lookupFunction<_RwC, _RwD>('ReadFile', isLeaf: true),
      // a write waits up to its timeout: not a leaf call, the error is read right after it
      _writeFile = k.lookupFunction<_RwC, _RwD>('WriteFile'),
      _lastError = k.lookupFunction<_LastErrorC, _LastErrorD>('GetLastError', isLeaf: true),
      _alloc = k.lookupFunction<_AllocC, _AllocD>('LocalAlloc'),
      _free = k.lookupFunction<_FreeC, _FreeD>('LocalFree'),
      _regOpen = a.lookupFunction<_RegOpenC, _RegOpenD>('RegOpenKeyExW'),
      _regEnumKey = a.lookupFunction<_RegEnumKeyC, _RegEnumKeyD>('RegEnumKeyExW'),
      _regEnumValue = a.lookupFunction<_RegEnumValueC, _RegEnumValueD>('RegEnumValueW'),
      _regQuery = a.lookupFunction<_RegQueryC, _RegQueryD>('RegQueryValueExW'),
      _regClose = a.lookupFunction<_HandleC, _HandleD>('RegCloseKey'),
      _locate = c.lookupFunction<_LocateC, _LocateD>('CM_Locate_DevNodeW'),
      _status = c.lookupFunction<_StatusC, _StatusD>('CM_Get_DevNode_Status');

  final _CreateFileD _createFile;
  final _HandleD _closeHandle;
  final _HandleBufD _getCommState, _setCommState, _setCommTimeouts;
  final _EscapeD _escape;
  final _RwD _readFile, _writeFile;
  final _LastErrorD _lastError;
  final _AllocD _alloc;
  final _FreeD _free;
  final _RegOpenD _regOpen;
  final _RegEnumKeyD _regEnumKey;
  final _RegEnumValueD _regEnumValue;
  final _RegQueryD _regQuery;
  final _HandleD _regClose;
  final _LocateD _locate;
  final _StatusD _status;

  static const _genericReadWrite = 0x80000000 | 0x40000000, _openExisting = 3, _keyRead = 0x20019;
  static const _invalidHandle = -1, _noMoreItems = 259, _regSz = 1, _dnHasProblem = 0x400, _dcbSize = 28;

  static const _enum = r'SYSTEM\CurrentControlSet\Enum';

  /// A Windows path of [parts].
  static String _path(List<String> parts) => parts.join(r'\');

  /// `HKEY_LOCAL_MACHINE`: (HKEY)(LONG)0x80000002, sign-extended.
  static const _hklm = -0x7ffffffe;

  // ---- memory and strings ----

  Pointer<Uint8> _zeroed(int n) {
    final p = _alloc(0x40, n); // LMEM_ZEROINIT
    if (p == nullptr) throw StateError('no memory for a serial call');
    return p;
  }

  T _with<T>(int n, T Function(Pointer<Uint8> p) use) {
    final p = _zeroed(n);
    try {
      return use(p);
    } finally {
      _free(p);
    }
  }

  T _wide<T>(String s, T Function(Pointer<Uint16> p) use) => _with((s.length + 1) * 2, (p) {
    p.cast<Uint16>().asTypedList(s.length).setAll(0, s.codeUnits);
    return use(p.cast<Uint16>());
  });

  static String _readWide(Pointer<Uint16> p, int max) {
    final units = p.asTypedList(max);
    final end = units.indexOf(0);
    return String.fromCharCodes(end < 0 ? units : units.sublist(0, end));
  }

  // ---- the port ----

  @override
  ({int handle, int error}) open(String port) => _wide(_path([r'\\.', port]), (name) {
    final h = _createFile(name, _genericReadWrite, 0, nullptr, _openExisting, 0, 0);
    return h == _invalidHandle ? (handle: -1, error: _lastError()) : (handle: h, error: 0);
  });

  @override
  ({Uint8List dcb, int error}) getCommState(int handle) => _with(_dcbSize, (p) {
    p.cast<Uint32>().value = _dcbSize; // DCBlength
    return _getCommState(handle, p) != 0
        ? (dcb: Uint8List.fromList(p.asTypedList(_dcbSize)), error: 0)
        : (dcb: Uint8List(0), error: _lastError());
  });

  @override
  int setCommState(int handle, Uint8List dcb) => _with(dcb.length, (p) {
    p.asTypedList(dcb.length).setAll(0, dcb);
    return _setCommState(handle, p) != 0 ? 0 : _lastError();
  });

  @override
  int setCommTimeouts(int handle, List<int> timeouts) => _with(timeouts.length * 4, (p) {
    p.cast<Uint32>().asTypedList(timeouts.length).setAll(0, timeouts);
    return _setCommTimeouts(handle, p) != 0 ? 0 : _lastError();
  });

  @override
  int escape(int handle, int function) => _escape(handle, function) != 0 ? 0 : _lastError();

  @override
  ({Uint8List bytes, int error}) read(int handle, int max) => _with(8 + max, (p) {
    final done = p.cast<Uint32>(), buf = p + 8;
    if (_readFile(handle, buf, max, done, nullptr) == 0) return (bytes: Uint8List(0), error: _lastError());
    return (bytes: Uint8List.fromList(buf.asTypedList(done.value)), error: 0);
  });

  @override
  ({int written, int error}) write(int handle, Uint8List data) => _with(8 + data.length, (p) {
    final done = p.cast<Uint32>(), buf = p + 8;
    buf.asTypedList(data.length).setAll(0, data);
    if (_writeFile(handle, buf, data.length, done, nullptr) == 0) return (written: done.value, error: _lastError());
    return (written: done.value, error: 0);
  });

  @override
  void close(int handle) => _closeHandle(handle);

  // ---- what is plugged in ----

  @override
  List<String> comPorts() {
    final ports = <String>[];
    _key(_hklm, r'HARDWARE\DEVICEMAP\SERIALCOMM', (key) {
      _with(1024 + 512 + 8, (p) {
        final name = p.cast<Uint16>(), data = p + 1024, lens = (p + 1536).cast<Uint32>();
        for (var i = 0; ; i++) {
          lens[0] = 512; // characters of the value's name
          lens[1] = 512; // bytes of its data
          final r = _regEnumValue(key, i, name, lens, nullptr, nullptr, data, lens + 1);
          if (r == _noMoreItems) break;
          if (r == 0) ports.add(_readWide(data.cast<Uint16>(), lens[1] ~/ 2));
        }
      });
    });
    return ports;
  }

  @override
  List<Win32UsbDevice> usbDevices() => [
    // FTDI's driver puts its ports under FTDIBUS (`VID_0403+PID_6001+...`); the others under USB
    for (final bus in const ['USB', 'FTDIBUS'])
      for (final device in _subkeys(_path([_enum, bus])))
        if (device.toUpperCase().contains('VID_'))
          for (final instance in _subkeys(_path([_enum, bus, device]))) ?_present(_path([bus, device, instance])),
  ];

  /// The device [id] when it is plugged in now, with its port and its problem; null when Windows only remembers it.
  Win32UsbDevice? _present(String id) => _with(12, (p) {
    final inst = p.cast<Uint32>(), status = (p + 4).cast<Uint32>(), problem = (p + 8).cast<Uint32>();
    if (_wide(id, (w) => _locate(inst, w, 0)) != 0) return null; // CR_SUCCESS only for a present device
    final hasProblem = _status(status, problem, inst.value, 0) == 0 && status.value & _dnHasProblem != 0;
    return Win32UsbDevice(id, portName: _portNameOf(id), problem: hasProblem ? problem.value : 0);
  });

  String? _portNameOf(String id) {
    String? port;
    _key(_hklm, _path([_enum, id, 'Device Parameters']), (key) {
      _with(512 + 8, (p) {
        final type = (p + 512).cast<Uint32>(), len = (p + 516).cast<Uint32>();
        len.value = 512;
        final r = _wide('PortName', (n) => _regQuery(key, n, nullptr, type, p, len));
        if (r == 0 && type.value == _regSz) port = _readWide(p.cast<Uint16>(), len.value ~/ 2);
      });
    });
    return port;
  }

  List<String> _subkeys(String path) {
    final names = <String>[];
    _key(_hklm, path, (key) {
      _with(512 + 4, (p) {
        final name = p.cast<Uint16>(), len = (p + 512).cast<Uint32>();
        for (var i = 0; ; i++) {
          len.value = 256;
          final r = _regEnumKey(key, i, name, len, nullptr, nullptr, nullptr, nullptr);
          if (r == _noMoreItems) break;
          if (r == 0) names.add(_readWide(name, len.value));
        }
      });
    });
    return names;
  }

  /// Runs [use] on the key [path] under [root], opened for reading; nothing when it is not there.
  void _key(int root, String path, void Function(int key) use) => _with(8, (out) {
    if (_wide(path, (p) => _regOpen(root, p, 0, _keyRead, out.cast<IntPtr>())) != 0) return;
    final key = out.cast<IntPtr>().value;
    try {
      use(key);
    } finally {
      _regClose(key);
    }
  });
}
