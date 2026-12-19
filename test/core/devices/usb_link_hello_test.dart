// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- the board's hello read as the firmware writes it (test/fixtures/usb_link_hello.json, which the firmware's host
// test writes byte for byte): its id and firmware, where it stands, and ready with its use and the settings' revision.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/devices/data/usb_link_hello.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = JsonReader.of(jsonDecode(File('test/fixtures/usb_link_hello.json').readAsStringSync()), context: 'vectors')
      .list('cases');

  test('every hello the firmware writes is read with what it says', () {
    expect(cases, hasLength(5));
    for (final row in cases) {
      final c = JsonReader.of(row, context: 'case');
      final said = c.string('hello');
      final name = c.string('name');
      if (said.isEmpty) continue; // the firmware writes no hello for it
      final hello = UsbLinkBoardHello.fromPayload(utf8.encode(said));
      expect(hello?.id, c.string('id'), reason: name);
      expect(hello?.state?.name, c.stringOrNull('link'), reason: name);
      final role = c.stringOrNull('role');
      expect(hello?.ready, role == null ? isNull : (role: role, revision: c.intOrNull('rev') ?? 0), reason: name);
    }
  });

  test('a link this app does not know, or a ready without its use, reads as not said', () {
    final hello = UsbLinkBoardHello.fromPayload(utf8.encode('{"id":"b1","link":"elsewhere","ready":{"rev":3}}'));
    expect(hello?.state, isNull);
    expect(hello?.ready, isNull);
  });

  test('a ready of another shape is no hello', () {
    expect(UsbLinkBoardHello.fromPayload(utf8.encode('{"id":"b1","ready":"yes"}')), isNull);
  });
}
