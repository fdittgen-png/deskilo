// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the USB link's frames against the vectors the board passes too (test/fixtures/usb_link_frames.json): each valid
// frame encodes to its wire bytes and decodes back; each invalid one is refused for its own reason; a reader fed the cable's
// bytes in any pieces finds every whole frame, and after lost bytes the next one.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _unhex(String h) => [
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
];

void main() {
  final fixture = jsonDecode(
    File('test/fixtures/usb_link_frames.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final valid = (fixture['valid']! as List).cast<Map<String, Object?>>();
  final invalid = (fixture['invalid']! as List).cast<Map<String, Object?>>();

  test(
    'the format agrees with the board: its version, its limit and its kinds',
    () {
      expect(fixture['version'], usbLinkVersion);
      expect(fixture['max_payload'], usbLinkMaxPayload);
      expect((fixture['kinds']! as Map).cast<String, int>(), {
        for (final k in UsbLinkKind.values) k.name: k.index,
      });
    },
  );

  for (final v in valid) {
    test('${v['name']}: encodes to its wire bytes and decodes back', () {
      final payload = _unhex(v['payload_hex']! as String);
      final frame = UsbLinkFrame(
        stream: v['stream']! as int,
        kind: UsbLinkKind.values[v['kind']! as int],
        payload: payload,
      );
      final wire = _unhex(v['wire_hex']! as String);
      expect(frame.encode(), wire);
      final back = decodeUsbLinkFrame(wire.sublist(0, wire.length - 1));
      expect(back.refusal, isNull);
      expect(back.frame!.stream, frame.stream);
      expect(back.frame!.kind, frame.kind);
      expect(back.frame!.payload, payload);
    });
  }

  for (final v in invalid) {
    test('${v['name']}: refused for its reason', () {
      final back = decodeUsbLinkFrame(_unhex(v['wire_hex']! as String));
      expect(back.frame, isNull);
      expect(back.refusal!.name, v['error']);
    });
  }

  test('a payload over the limit is not made into a frame', () {
    expect(
      () => UsbLinkFrame(
        stream: 1,
        kind: UsbLinkKind.data,
        payload: Uint8List(usbLinkMaxPayload + 1),
      ),
      throwsArgumentError,
    );
  });

  test('the reader finds every frame in bytes cut anywhere, and the next one after lost bytes', () {
    final frames = [
      for (final v in valid)
        UsbLinkFrame(
          stream: v['stream']! as int,
          kind: UsbLinkKind.values[v['kind']! as int],
          payload: _unhex(v['payload_hex']! as String),
        ),
    ];
    final cable = [for (final f in frames) ...f.encode()];
    final reader = UsbLinkReader();
    final read = <UsbLinkDecoded>[];
    for (var i = 0; i < cable.length; i += 7) {
      read.addAll(
        reader.feed(
          cable.sublist(i, i + 7 > cable.length ? cable.length : i + 7),
        ),
      );
    }
    expect(read.map((d) => d.refusal), everyElement(isNull));
    expect(
      [for (final d in read) d.frame!.payload],
      [for (final f in frames) f.payload],
    );

    // the start of a frame lost: that one is refused, the next one read
    final next = UsbLinkFrame(
      stream: 7,
      kind: UsbLinkKind.data,
      payload: utf8.encode('abc'),
    );
    final cut = frames[1].encode().sublist(3);
    final afterLoss = UsbLinkReader().feed([...cut, ...next.encode()]);
    expect(afterLoss, hasLength(2));
    expect(afterLoss.first.frame, isNull);
    expect(afterLoss.last.frame!.payload, utf8.encode('abc'));
  });
}
