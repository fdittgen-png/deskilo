// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- the USB ids behind the serial ports of macOS and Linux, so a port is known as a board's flash bridge or its
// own USB before it is opened (usb_port_info.dart). Linux keeps them in sysfs beside the tty; macOS in its I/O registry,
// read through `ioreg`. A computer that does not answer (a sandbox, no sysfs) gives no ids: its ports are of unknown
// kind, never refused for it.
import 'dart:io';

import 'package:meta/meta.dart' show visibleForTesting;

import '../trace/trace_logger.dart';

/// A port's USB vendor and product ids.
typedef UsbIds = ({int vendorId, int productId});

final _vendor = RegExp(r'"idVendor" = (\d+)');
final _product = RegExp(r'"idProduct" = (\d+)');
final _callout = RegExp(r'"IOCalloutDevice" = "([^"]+)"');

/// The ids of each port named in the text of `ioreg -r -c IOUSBHostDevice -l`: a port's device is the nearest one
/// above it, and a device's ids are written before anything beneath it, so the ids last read are its own.
@visibleForTesting
Map<String, UsbIds> parseIoregPorts(String text) {
  final out = <String, UsbIds>{};
  int? vendor, product;
  for (final line in text.split('\n')) {
    if (_vendor.firstMatch(line) case final m?) vendor = int.parse(m.group(1)!);
    if (_product.firstMatch(line) case final m?) product = int.parse(m.group(1)!);
    if (_callout.firstMatch(line) case final m? when vendor != null && product != null) {
      out[m.group(1)!] = (vendorId: vendor, productId: product);
    }
  }
  return out;
}

/// The ids of the tty [name] (`ttyUSB0`) under [sysRoot]: its device's directory, then each parent, until one holds
/// `idVendor` and `idProduct`.
@visibleForTesting
UsbIds? linuxPortIds(String name, {String sysRoot = '/sys'}) {
  try {
    final root = Directory(sysRoot).resolveSymbolicLinksSync();
    var dir = Directory('$root/class/tty/$name/device').resolveSymbolicLinksSync();
    while (dir.length > root.length) {
      final vendor = File('$dir/idVendor'), product = File('$dir/idProduct');
      if (vendor.existsSync() && product.existsSync()) {
        return (
          vendorId: int.parse(vendor.readAsStringSync().trim(), radix: 16),
          productId: int.parse(product.readAsStringSync().trim(), radix: 16),
        );
      }
      dir = Directory(dir).parent.path;
    }
  } on FileSystemException catch (e, st) {
    TraceLogger.instance.warn('devices', 'a port has no USB device in sysfs', error: e, stackTrace: st);
  } on FormatException catch (e, st) {
    TraceLogger.instance.warn('devices', 'a port has unreadable USB ids in sysfs', error: e, stackTrace: st);
  }
  return null;
}

/// The ids of this computer's ports, by path.
Map<String, UsbIds> posixPortIds(List<String> paths) {
  if (Platform.isLinux) {
    return {
      for (final p in paths) p: ?linuxPortIds(p.split('/').last),
    };
  }
  try {
    final r = Process.runSync('/usr/sbin/ioreg', const ['-r', '-c', 'IOUSBHostDevice', '-l']);
    if (r.exitCode == 0 && r.stdout is String) return parseIoregPorts(r.stdout as String);
    TraceLogger.instance.warn('devices', 'the I/O registry did not answer (exit ${r.exitCode})');
  } on ProcessException catch (e, st) {
    TraceLogger.instance.warn('devices', 'the I/O registry cannot be read', error: e, stackTrace: st);
  }
  return const {};
}
