// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 — a picked or dropped file is sized before it is read; a file the
// device does not hand over, or bytes that are not UTF-8 where text is
// expected, are refused with their reason.
import 'dart:typed_data';

import 'package:deskilo/core/files/picked_file_read.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';

class _File extends XFile {
  _File(this.bytes, {this.fails = false}) : super.fromData(bytes, name: 'f');

  final Uint8List bytes;
  final bool fails;
  bool read = false;

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async {
    read = true;
    if (fails) throw StateError('not handed over');
    return bytes;
  }
}

void main() {
  test('a file within the limit is read', () async {
    final file = _File(Uint8List.fromList([104, 105]));
    final read = await readPickedText(file, maxBytes: 2);
    expect(read, isA<FileReadOk<String>>().having((r) => r.value, 'value', 'hi'));
  });

  test('a file over the limit is refused before it is read', () async {
    final file = _File(Uint8List(3));
    final read = await readPickedBytes(file, maxBytes: 2);
    expect(read, isA<FileReadRefused<Uint8List>>()
        .having((r) => r.reason, 'reason', FileReadRefusal.tooLarge));
    expect(file.read, isFalse);
  });

  test('a file the device does not hand over is unreadable', () async {
    final read = await readPickedBytes(_File(Uint8List(1), fails: true),
        maxBytes: null);
    expect(read, isA<FileReadRefused<Uint8List>>()
        .having((r) => r.reason, 'reason', FileReadRefusal.unreadable));
  });

  test('bytes that are not UTF-8 are not text', () async {
    final read = await readPickedText(
        _File(Uint8List.fromList([0xff, 0xfe, 0x00])), maxBytes: null);
    expect(read, isA<FileReadRefused<String>>()
        .having((r) => r.reason, 'reason', FileReadRefusal.notText));
  });

  test('every refusal has its sentence', () {
    final l10n = AppLocalizationsEn();
    for (final reason in FileReadRefusal.values) {
      expect(fileReadRefusalText(l10n, reason), isNotEmpty);
    }
  });
}
