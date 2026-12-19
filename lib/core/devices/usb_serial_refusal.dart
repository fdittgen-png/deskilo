// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- why a serial port of this computer could not be used, as the person can act on it: another program holds the
// port, the computer refuses it, the board is plugged in but its USB driver is not installed, or the board went away.
// Thrown by the Windows port (usb_serial_windows.dart); the installer says each in words (board_install_texts.dart).

import '../failure/app_failure.dart' show TypedRefusal;

/// What stopped a serial port.
enum UsbSerialProblem {
  /// Another program (or this app, for another task) holds the port: closing it frees the port.
  inUse,

  /// The computer refuses the port: switched off in the device manager, or forbidden by its policy.
  accessDenied,

  /// The board is plugged in, but the driver of its USB serial chip is not installed: it has no port yet.
  driverMissing,

  /// The port is not there (any more): the cable was pulled, or the board restarted under another number.
  gone,

  /// A write did not reach the board within its time: the board does not take bytes.
  timedOut,

  /// Anything else the system answered; [UsbSerialRefused.code] says what.
  failed,
}

/// A serial port refused for [problem]; [code] is the system's own error number, kept for the trace.
class UsbSerialRefused implements TypedRefusal {
  const UsbSerialRefused(this.path, this.problem, {this.code = 0});

  /// The port (`COM4`).
  final String path;

  final UsbSerialProblem problem;

  final int code;

  @override
  String toString() => 'UsbSerialRefused($path, ${problem.name}, code $code)';
}
