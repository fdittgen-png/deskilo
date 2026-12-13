// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a serial port of this computer as the ROM loader needs it: its bytes, its control lines and its speed.
import 'dart:async';

import '../usb_serial.dart';
import 'esp_rom_loader.dart';

/// [port] for the loader; [port] must also set its lines ([UsbSerialLines]).
class UsbEspSerial implements EspSerial {
  UsbEspSerial(this.port) : _lines = port as UsbSerialLines;

  final UsbSerialPort port;
  final UsbSerialLines _lines;

  @override
  Stream<List<int>> get bytes => port.bytes;

  @override
  Future<void> write(List<int> data) async => port.write(data);

  @override
  Future<void> setSignals({required bool dtr, required bool rts}) async => _lines.setSignals(dtr: dtr, rts: rts);

  @override
  Future<void> setBaudRate(int baud) async => _lines.setBaudRate(baud);

  @override
  Future<void> pause(Duration time) => Future<void>.delayed(time);
}
