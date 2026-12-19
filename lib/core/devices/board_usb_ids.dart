// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- how a port is known for a board before it is opened: the USB vendor and product ids of the chip behind it,
// per board profile (device_code.dart). A board can show two ports: its USB-to-UART bridge, whose DTR and RTS lines
// drive the chip's reset and download pins (the port that flashes it), and the chip's own USB (USB-Serial/JTAG), whose
// lines are emulated. The ids are those the chips' makers publish; which chip each board carries is the boards' makers'
// documentation, proven on the bench per board.
import 'device_code.dart' show BoardProfile;

/// What a board's port is.
enum BoardUsbRole {
  /// A USB-to-UART bridge (CH340, CH9102, CP2102): its DTR and RTS restart the chip into its loader. The flash port.
  flashUart,

  /// The chip's own USB (Espressif USB-Serial/JTAG): there while the chip runs, gone while it restarts.
  nativeUsb,
}

/// One USB chip, by its ids.
class _UsbChip {
  const _UsbChip(this.vendorId, this.productId, this.role);

  final int vendorId, productId;
  final BoardUsbRole role;
}

// WCH CH340/CH341 and CH9102/CH343, Silicon Labs CP210x, Espressif's USB-Serial/JTAG (ESP32-S3, C3, C6, P4)
const _ch340 = _UsbChip(0x1a86, 0x7523, BoardUsbRole.flashUart);
const _ch9102 = _UsbChip(0x1a86, 0x55d4, BoardUsbRole.flashUart);
const _cp2102 = _UsbChip(0x10c4, 0xea60, BoardUsbRole.flashUart);
const _espUsbJtag = _UsbChip(0x303a, 0x1001, BoardUsbRole.nativeUsb);

/// The chips each board is sold with: a model built in batches can carry another bridge than the first one, so every
/// bridge its maker names is listed.
const Map<BoardProfile, List<_UsbChip>> _boardUsbChips = {
  BoardProfile.e32r40t: [_ch340, _ch9102],
  BoardProfile.ideaspark: [_ch340, _cp2102],
  BoardProfile.e32r28t: [_ch340, _ch9102],
  // its UART port (a CH340) flashes it; its USB port is the P4's own
  BoardProfile.crowpanelP4: [_ch340, _espUsbJtag],
};

/// The boards a port with [vendorId] and [productId] may be, with what the port is on each; empty for a chip no
/// known board carries.
List<({BoardProfile profile, BoardUsbRole role})> boardUsbMatches(int vendorId, int productId) => [
  for (final MapEntry(key: profile, value: chips) in _boardUsbChips.entries)
    for (final chip in chips)
      if (chip.vendorId == vendorId && chip.productId == productId) (profile: profile, role: chip.role),
];

/// The role of the port [profile]'s link runs on once it is installed: the chip's own USB where the board has one (the
/// link firmware speaks USB-Serial/JTAG), its bridge otherwise.
BoardUsbRole boardRuntimeRole(BoardProfile profile) =>
    (_boardUsbChips[profile] ?? const []).any((c) => c.role == BoardUsbRole.nativeUsb)
    ? BoardUsbRole.nativeUsb
    : BoardUsbRole.flashUart;
