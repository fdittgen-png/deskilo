// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the framing an ESP32's built-in bootloader speaks on its serial port (SLIP, RFC 1055): each packet between two
// 0xC0, a 0xC0 inside it sent as 0xDB 0xDC and a 0xDB as 0xDB 0xDD.
import 'dart:typed_data';

const int _end = 0xC0, _esc = 0xDB, _escEnd = 0xDC, _escEsc = 0xDD;

/// [packet] framed for the wire.
Uint8List slipEncode(List<int> packet) {
  final out = BytesBuilder(copy: false)..addByte(_end);
  for (final b in packet) {
    if (b == _end) {
      out
        ..addByte(_esc)
        ..addByte(_escEnd);
    } else if (b == _esc) {
      out
        ..addByte(_esc)
        ..addByte(_escEsc);
    } else {
      out.addByte(b);
    }
  }
  return (out..addByte(_end)).takeBytes();
}

/// Reads packets out of bytes as they arrive, in any pieces; bytes outside a packet (the board's boot log) are dropped.
class SlipDecoder {
  final BytesBuilder _packet = BytesBuilder(copy: false);
  bool _inside = false;
  bool _escaped = false;

  /// The packets [chunk] completes, in order.
  List<Uint8List> add(List<int> chunk) {
    final done = <Uint8List>[];
    for (final b in chunk) {
      if (b == _end) {
        if (_inside && _packet.isNotEmpty) done.add(_packet.takeBytes());
        _packet.clear();
        _inside = true;
        _escaped = false;
      } else if (!_inside) {
        continue;
      } else if (_escaped) {
        _escaped = false;
        _packet.addByte(switch (b) {
          _escEnd => _end,
          _escEsc => _esc,
          _ => b,
        });
      } else if (b == _esc) {
        _escaped = true;
      } else {
        _packet.addByte(b);
      }
    }
    return done;
  }
}
