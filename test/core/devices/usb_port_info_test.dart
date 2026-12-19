// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- what a port is before it is opened, and the limits of the search for a board that went away. The invariant:
// a port's USB ids are read from macOS' I/O registry (the ids of the device nearest above the port) and from Linux'
// sysfs (the nearest parent holding them); a port is a board's flash bridge, its own USB, or of unknown kind, and only
// a port a board's link may run on is searched; the search's limits are whole numbers within their ranges, the longest
// pause never shorter than the first, and a kept value out of range reads as its default.
import 'dart:io';

import 'package:deskilo/core/devices/board_usb_ids.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/usb_port_info.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/devices/usb_serial_describe_posix.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two devices as `ioreg -r -c IOUSBHostDevice -l` prints them: a CH340 bridge, then the P4's own USB.
const _ioreg = '''
+-o USB Serial@00110000  <class IOUSBHostDevice, id 0x100000a11, registered, matched, active, busy 0 (12 ms), retain 26>
    {
      "idProduct" = 29987
      "idVendor" = 6790
      "USB Product Name" = "USB Serial"
    }
    +-o IOUSBHostInterface@0  <class IOUSBHostInterface, id 0x100000a14, registered, matched, active, busy 0 (5 ms), retain 7>
      | {
      |   "idProduct" = 29987
      |   "idVendor" = 6790
      | }
      +-o IOSerialBSDClient  <class IOSerialBSDClient, id 0x100000a1b, registered, matched, active, busy 0 (0 ms), retain 6>
          {
            "IOCalloutDevice" = "/dev/cu.usbserial-110"
            "IODialinDevice" = "/dev/tty.usbserial-110"
          }
+-o USB JTAG/serial debug unit@00120000  <class IOUSBHostDevice, id 0x100000b01, registered, matched, active, busy 0 (3 ms), retain 30>
    {
      "idProduct" = 4097
      "idVendor" = 12346
    }
    +-o IOSerialBSDClient  <class IOSerialBSDClient, id 0x100000b0c, registered, matched, active, busy 0 (0 ms), retain 6>
        {
          "IOCalloutDevice" = "/dev/cu.usbmodem1201"
        }
''';

void main() {
  test('macOS: each port has the ids of the device above it', () {
    expect(parseIoregPorts(_ioreg), {
      '/dev/cu.usbserial-110': (vendorId: 0x1a86, productId: 0x7523),
      '/dev/cu.usbmodem1201': (vendorId: 0x303a, productId: 0x1001),
    });
    expect(parseIoregPorts(''), isEmpty);
  });

  test("Linux: a tty's ids are those of its nearest parent holding them; a tty without any has none", () {
    final root = Directory.systemTemp.createTempSync('sys');
    addTearDown(() => root.deleteSync(recursive: true));
    final usb = Directory('${root.path}/devices/usb1/1-1')..createSync(recursive: true);
    File('${usb.path}/idVendor').writeAsStringSync('303a\n');
    File('${usb.path}/idProduct').writeAsStringSync('1001\n');
    final iface = Directory('${usb.path}/1-1:1.0')..createSync();
    Directory('${root.path}/class/tty/ttyACM0').createSync(recursive: true);
    Link('${root.path}/class/tty/ttyACM0/device').createSync(iface.path);
    expect(linuxPortIds('ttyACM0', sysRoot: root.path), (vendorId: 0x303a, productId: 0x1001));
    expect(linuxPortIds('ttyS0', sysRoot: root.path), isNull);
  });

  test("a port's kind: the flash bridge, the board's own USB, or unknown; the P4's link is on its own USB", () {
    UsbPortInfo of(int v, int p) => UsbPortInfo(path: 'x', vendorId: v, productId: p, boards: boardUsbMatches(v, p));
    expect(of(0x1a86, 0x7523).role, BoardUsbRole.flashUart);
    expect(of(0x303a, 0x1001).role, BoardUsbRole.nativeUsb);
    expect(of(0x0403, 0x6001).role, isNull);
    expect(boardRuntimeRole(BoardProfile.crowpanelP4), BoardUsbRole.nativeUsb);
    expect(boardRuntimeRole(BoardProfile.e32r40t), BoardUsbRole.flashUart);
    // a CH340 may be an E32R40T's link port, never a P4's
    expect(of(0x1a86, 0x7523).mayCarryLink, isTrue);
    expect(of(0x1a86, 0x7523).mayCarryLinkOf(BoardProfile.crowpanelP4), isFalse);
    expect(of(0x303a, 0x1001).mayCarryLinkOf(BoardProfile.crowpanelP4), isTrue);
    expect(const UsbPortInfo(path: 'x').mayCarryLink, isTrue, reason: 'a port of unknown kind is searched');
  });

  group('the search limits', () {
    Map<RecoveryWait, String> texts(int first, int longest, int giveUp, int hello) => {
      RecoveryWait.first: '$first',
      RecoveryWait.longest: '$longest',
      RecoveryWait.giveUp: '$giveUp',
      RecoveryWait.hello: '$hello',
    };

    test('are whole numbers within their ranges, the longest pause never shorter than the first', () {
      expect(RecoveryWaits.check(texts(2, 60, 60, 12)), isEmpty);
      expect(RecoveryWaits.parse(texts(5, 10, 30, 20))!.value(RecoveryWait.longest), 10);
      expect(RecoveryWaits.check(texts(0, 60, 60, 12)), {RecoveryWait.first: RecoveryWaitProblem.outOfRange});
      expect(RecoveryWaits.check(texts(2, 60, 2000, 5)), {
        RecoveryWait.giveUp: RecoveryWaitProblem.outOfRange,
        RecoveryWait.hello: RecoveryWaitProblem.outOfRange,
      });
      expect(RecoveryWaits.check(texts(30, 10, 60, 12)), {RecoveryWait.longest: RecoveryWaitProblem.shorterThanFirst});
      expect(RecoveryWaits.parse(texts(30, 10, 60, 12)), isNull);
    });

    test('kept and read back; a value out of range reads as its default, a longest shorter than the first as it', () {
      final w = RecoveryWaits.parse(texts(3, 90, 120, 15))!;
      expect(RecoveryWaits.fromJson(w.toJson()), w);
      expect(RecoveryWaits.fromJson({'first': 0, 'giveUp': 5000}), RecoveryWaits());
      expect(RecoveryWaits.fromJson({'first': 50, 'longest': 10}).value(RecoveryWait.longest), 50);
      expect(RecoveryWaits.fromJson('nonsense'), RecoveryWaits());
    });

    test('the defaults bound the search: a first try soon, a minute at most between tries, an hour in all', () {
      final w = RecoveryWaits();
      expect(w.pause(0), const Duration(seconds: 2));
      expect(w.pause(20), const Duration(minutes: 1));
      expect(w.giveUp(), const Duration(hours: 1));
      expect(w.hello(), const Duration(seconds: 12));
    });
  });
}
