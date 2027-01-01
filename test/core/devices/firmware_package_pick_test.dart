// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5145 — a board package as picked is read only as far as it is needed:
// two files of one name are refused before any is read, every image's length
// is checked against install.json before any image is read, and a file the
// package does not name is never read (made-up bytes only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/data/firmware_package_pick.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';

final _image = Uint8List.fromList(List.generate(4096, (i) => i & 0xff));

Uint8List _index({int? size}) => utf8.encode(
  jsonEncode({
    'format': 1,
    'profile': 'ideaspark_st7789_v1',
    'chip': 'esp32',
    'version': '1.5.0',
    ...flashFields,
    'images': [
      {
        'offset': 0x20000,
        'file': 'deskilo_till.bin',
        'size': size ?? _image.length,
        'sha256': sha256.convert(_image).toString(),
      },
    ],
  }),
);

/// A picked file that records whether its bytes were asked for (named by
/// hand: `XFile.fromData` keeps no name on the desktop implementation).
class _Picked extends XFile {
  _Picked(this.bytes, this._name) : super.fromData(bytes);

  final Uint8List bytes;
  final String _name;
  bool read = false;

  @override
  String get name => _name;

  @override
  Future<Uint8List> readAsBytes() async {
    read = true;
    return bytes;
  }
}

Matcher _refused(FirmwarePackageProblem problem, [String? detail]) => throwsA(
  isA<FirmwarePackageRefused>()
      .having((e) => e.problem, 'problem', problem)
      .having((e) => e.detail, 'detail', detail ?? anything),
);

void main() {
  test('install.json and the images it names are read; another file is not',
      () async {
    final notes = _Picked(Uint8List(3), 'notes.txt');
    final read = await readPickedPackage([
      _Picked(_index(), 'install.json'),
      _Picked(_image, 'deskilo_till.bin'),
      notes,
    ]);
    expect(read.keys, unorderedEquals(['install.json', 'deskilo_till.bin']));
    expect(read['deskilo_till.bin'], _image);
    expect(notes.read, isFalse);
  });

  test('two files of one name are refused before any is read', () async {
    final first = _Picked(_index(), 'install.json');
    final second = _Picked(_index(), 'install.json');
    await expectLater(
      readPickedPackage([first, second]),
      _refused(FirmwarePackageProblem.duplicateName, 'install.json'),
    );
    expect(first.read || second.read, isFalse);
  });

  test('an image longer than install.json declares is refused unread',
      () async {
    final image = _Picked(_image, 'deskilo_till.bin');
    await expectLater(
      readPickedPackage([_Picked(_index(size: 16), 'install.json'), image]),
      _refused(FirmwarePackageProblem.imageChanged, 'deskilo_till.bin'),
    );
    expect(image.read, isFalse);
  });

  test('an install.json that is not text is unreadable', () async {
    await expectLater(
      readPickedPackage([
        _Picked(Uint8List.fromList([0xff, 0xfe, 0x00]), 'install.json'),
      ]),
      _refused(FirmwarePackageProblem.unreadable),
    );
  });

  test('without install.json the package is unreadable', () async {
    await expectLater(
      readPickedPackage([_Picked(_image, 'deskilo_till.bin')]),
      _refused(FirmwarePackageProblem.unreadable, 'install.json'),
    );
  });
}
