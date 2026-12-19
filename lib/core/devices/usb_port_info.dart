// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- what this computer says about a serial port before it is opened, on every platform that can say it: the USB
// ids of the chip behind it, the boards it may be with what the port is on each (board_usb_ids.dart), and a problem the
// system already reports (a board plugged in without its driver has no port at all). Windows reads it from its device
// tree, Linux from sysfs, macOS from its I/O registry; a platform that cannot say it describes nothing.
import 'package:meta/meta.dart' show immutable;

import 'board_usb_ids.dart';
import 'device_code.dart' show BoardProfile;
import 'usb_serial_refusal.dart';

/// One port, or one board plugged in without a port.
@immutable
class UsbPortInfo {
  const UsbPortInfo({this.path, this.vendorId, this.productId, this.boards = const [], this.problem});

  /// The port (`COM4`, `/dev/cu.usbmodem1101`); none for a board whose driver is missing.
  final String? path;

  /// The USB ids of the chip behind it; none for a port that is not on USB or whose ids cannot be read.
  final int? vendorId, productId;

  /// The boards it may be, and what the port is on each.
  final List<({BoardProfile profile, BoardUsbRole role})> boards;

  /// Why it cannot be used, when the system already says so.
  final UsbSerialProblem? problem;

  /// What the port is when every board it may be agrees; null when nothing is known of it.
  BoardUsbRole? get role => switch ({for (final b in boards) b.role}) {
    final roles when roles.length == 1 => roles.single,
    _ => null,
  };

  /// Whether a board's link may run on this port: it may be a board whose link port has this role, or nothing is known
  /// of it. The flash bridge of a board whose link is on its own USB is never searched.
  bool get mayCarryLink => boards.isEmpty || boards.any((b) => b.role == boardRuntimeRole(b.profile));

  /// Whether [profile]'s link may run on this port: nothing is known of it, or it is that board's link port.
  bool mayCarryLinkOf(BoardProfile profile) =>
      boards.isEmpty || boards.any((b) => b.profile == profile && b.role == boardRuntimeRole(profile));
}

/// Ports that can be described before they are opened.
abstract interface class UsbSerialDescribe {
  /// Every port with the board it may be, and every known board plugged in without a port (its driver missing).
  List<UsbPortInfo> describe();
}
