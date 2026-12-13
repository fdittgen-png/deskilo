// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the cable to a board, as the app sees it: a serial port of this computer that carries the board's frames. Our
// own small interface, no plugin (a plugin would compile native code into every Android build): termios through FFI on
// macOS and Linux, the Win32 API on Windows, and none on the web. The right one is chosen by a conditional import.
import 'usb_link_relay.dart' show UsbLinkConnect;
import 'usb_serial_none.dart'
    if (dart.library.ffi) 'usb_serial_native.dart'
    as platform;

/// An open serial port: the bytes it receives, what is written to it, its end.
abstract interface class UsbSerialPort {
  /// The port's path (`/dev/cu.usbmodem21201`, `COM4`).
  String get path;

  /// The bytes the board sends, as they arrive; the stream ends when the port is closed or the cable pulled.
  Stream<List<int>> get bytes;

  /// Writes [data] to the board.
  void write(List<int> data);

  Future<void> close();
}

/// #4466 -- a port whose control lines and speed the app sets: what flashes a board.
abstract interface class UsbSerialLines {
  /// Sets DTR and RTS: on the usual boards RTS holds the chip in reset and DTR its download pin.
  void setSignals({required bool dtr, required bool rts});

  void setBaudRate(int baud);
}

/// The serial ports of this computer.
abstract interface class UsbSerialPorts {
  /// The paths of the ports a board may be on now.
  List<String> list();

  /// Opens [path] raw: every byte passes as it is, in both directions.
  UsbSerialPort open(String path);
}

/// This computer's serial ports, or none where the platform has no cable (the web).
UsbSerialPorts? usbSerialPorts() => platform.usbSerialPorts();

/// How this computer opens a connection to the installation for a board's stream, or none (the web).
UsbLinkConnect? usbLinkConnect() => platform.usbLinkConnect();
