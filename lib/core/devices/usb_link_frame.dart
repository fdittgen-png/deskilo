// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the frames a board without Wi-Fi exchanges with the app on the computer it is plugged into. A frame is
// [version][stream][kind][length, 2 bytes big-endian][payload][CRC-16/CCITT-FALSE of all before it, 2 bytes], sent
// COBS-encoded and ended by one 0x00, so a reader finds the next frame after any lost byte. The board reads the same
// format (firmware/till/main/usb_link_frame.c); test/fixtures/usb_link_frames.json holds the vectors both pass.
import 'dart:typed_data';

import 'package:meta/meta.dart' show immutable, visibleForTesting;

/// The format's version; a frame of another one is refused.
@visibleForTesting
const int usbLinkVersion = 1;

/// The most bytes a frame carries.
const int usbLinkMaxPayload = 1024;

const int _header = 5;

/// What a frame says: the board names itself, a stream is opened to the installation, bytes on it, its end, a refusal,
/// and the app's answer that it opened the stream (the board sends on a stream only after it). #5124: the app's one-time
/// challenge to the board on the cable, and the board's proof that it is the board of the QR scanned (both on stream 0).
enum UsbLinkKind { hello, open, data, close, error, accepted, challenge, proof }

/// Why bytes between two delimiters are not a frame.
enum UsbLinkRefusal { cobs, length, crc, version, kind }

/// One frame of the USB link.
@immutable
class UsbLinkFrame {
  UsbLinkFrame({
    required this.stream,
    required this.kind,
    required List<int> payload,
  }) : payload = Uint8List.fromList(payload) {
    if (stream < 0 || stream > 255) throw ArgumentError.value(stream, 'stream');
    if (payload.length > usbLinkMaxPayload) {
      throw ArgumentError.value(payload.length, 'payload');
    }
  }

  final int stream;
  final UsbLinkKind kind;
  final Uint8List payload;

  /// The frame as it goes on the cable, its closing 0x00 included.
  Uint8List encode() {
    final body = BytesBuilder(copy: false)
      ..add([
        usbLinkVersion,
        stream,
        kind.index,
        payload.length >> 8,
        payload.length & 0xFF,
      ])
      ..add(payload);
    final bytes = body.toBytes();
    final c = _crc16(bytes);
    final framed = Uint8List.fromList([...bytes, c >> 8, c & 0xFF]);
    return Uint8List.fromList([..._cobsEncode(framed), 0]);
  }
}

/// The answer of [decodeUsbLinkFrame]: a frame, or why the bytes are not one.
typedef UsbLinkDecoded = ({UsbLinkFrame? frame, UsbLinkRefusal? refusal});

/// One frame from [wire], the bytes between two delimiters (the 0x00 not included).
@visibleForTesting
UsbLinkDecoded decodeUsbLinkFrame(List<int> wire) {
  final body = _cobsDecode(wire);
  if (body == null) return (frame: null, refusal: UsbLinkRefusal.cobs);
  if (body.length < _header + 2) {
    return (frame: null, refusal: UsbLinkRefusal.length);
  }
  final len = (body[3] << 8) | body[4];
  if (len > usbLinkMaxPayload || body.length != _header + len + 2) {
    return (frame: null, refusal: UsbLinkRefusal.length);
  }
  final crc = (body[_header + len] << 8) | body[_header + len + 1];
  if (crc != _crc16(body.sublist(0, _header + len))) {
    return (frame: null, refusal: UsbLinkRefusal.crc);
  }
  if (body[0] != usbLinkVersion) {
    return (frame: null, refusal: UsbLinkRefusal.version);
  }
  if (body[2] >= UsbLinkKind.values.length) {
    return (frame: null, refusal: UsbLinkRefusal.kind);
  }
  return (
    frame: UsbLinkFrame(
      stream: body[1],
      kind: UsbLinkKind.values[body[2]],
      payload: body.sublist(_header, _header + len),
    ),
    refusal: null,
  );
}

/// CRC-16/CCITT-FALSE (polynomial 0x1021, start 0xFFFF).
int _crc16(List<int> data) {
  var c = 0xFFFF;
  for (final b in data) {
    c ^= b << 8;
    for (var i = 0; i < 8; i++) {
      c = (c & 0x8000) != 0 ? ((c << 1) ^ 0x1021) & 0xFFFF : (c << 1) & 0xFFFF;
    }
  }
  return c;
}

List<int> _cobsEncode(List<int> input) {
  final out = <int>[0];
  var codeAt = 0;
  var code = 1;
  for (final b in input) {
    if (b == 0) {
      out[codeAt] = code;
      codeAt = out.length;
      out.add(0);
      code = 1;
    } else {
      out.add(b);
      if (++code == 0xFF) {
        out[codeAt] = code;
        codeAt = out.length;
        out.add(0);
        code = 1;
      }
    }
  }
  out[codeAt] = code;
  return out;
}

Uint8List? _cobsDecode(List<int> input) {
  final out = <int>[];
  var i = 0;
  while (i < input.length) {
    final code = input[i++];
    if (code == 0 || i + code - 1 > input.length) return null;
    for (var k = 1; k < code; k++) {
      if (input[i] == 0) return null;
      out.add(input[i++]);
    }
    if (code != 0xFF && i < input.length) out.add(0);
  }
  return Uint8List.fromList(out);
}

/// #4906 -- the frames of a byte stream from the cable, as they end: bytes are fed as they come, each 0x00 closes one, and
/// bytes that are not a frame (a start lost, a byte flipped) are reported once and skipped.
class UsbLinkReader {
  final List<int> _pending = [];

  /// The bytes held for the frame being read: never more than a frame can hold, whatever arrives without a delimiter.
  @visibleForTesting
  int get buffered => _pending.length;

  /// The frames and refusals that [bytes] completed, in order.
  List<UsbLinkDecoded> feed(List<int> bytes) {
    final done = <UsbLinkDecoded>[];
    for (final b in bytes) {
      if (b != 0) {
        // a run with no delimiter longer than any frame is not one: dropped, said once its 0x00 comes
        if (_pending.length <= usbLinkMaxPayload * 2) _pending.add(b);
        continue;
      }
      if (_pending.isNotEmpty) done.add(decodeUsbLinkFrame(_pending));
      _pending.clear();
    }
    return done;
  }
}
