// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- what a board's own part still holds, read back from bytes ESP-IDF's generator wrote: the names and the id,
// an erased value no longer there, and a damaged part read as none at all rather than as empty (made-up values only).
import 'dart:typed_data';

import 'package:deskilo/core/devices/esp_rom/nvs_image.dart';
import 'package:deskilo/core/devices/esp_rom/nvs_read.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';

void main() {
  test('the values the generator wrote, by namespace and name', () {
    final v = NvsValues.read(boardAttempts(payment: true))!;
    expect(v.holds('pay', 'attempt'), isTrue);
    expect(v.holds('device', 'secret'), isTrue);
    expect(v.string('device', 'id'), attemptsBoardId);
    expect(v.holds('pay', 'secret'), isFalse);
    // bytes are never taken out as text
    expect(v.string('device', 'secret'), isNull);
  });

  test('a value the board erased is not there any more', () {
    final v = NvsValues.read(boardAttempts(payment: false))!;
    expect(v.holds('pay', 'attempt'), isFalse);
    expect(v.string('device', 'id'), attemptsBoardId);
  });

  test('the settings this app writes, over several pages', () {
    final v = NvsValues.read(
      nvsStringPartition(namespace: 'cfg', size: 0x6000, values: [for (var i = 0; i < 90; i++) ('k$i', 'value $i')]),
    )!;
    expect([for (var i = 0; i < 90; i++) v.string('cfg', 'k$i')], [for (var i = 0; i < 90; i++) 'value $i']);
  });

  test('an erased part holds nothing; a damaged one is no answer', () {
    expect(NvsValues.read(Uint8List(0x6000)..fillRange(0, 0x6000, 0xff))!.holds('pay', 'attempt'), isFalse);
    for (final (why, at, value) in [
      ('a page state no board writes', 0, 0x12),
      ('a page header changed', 5, 0x01),
      ('an entry changed', 64 + 32 + 9, 0x00),
      ('a length past the page', 64 + 32 + 2, 0xf0),
      ('something in a page marked erased', 0x1000 + 100, 0x00),
    ]) {
      expect(NvsValues.read(boardAttempts(payment: true)..[at] = value), isNull, reason: why);
    }
  });
}
