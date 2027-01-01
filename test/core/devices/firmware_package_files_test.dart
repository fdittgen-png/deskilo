// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a package as the person picks it: install.json and its images by name are read at once; without a readable
// install.json, or without an image it names, it is refused with the reason (made-up bytes only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/data/firmware_package_files.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';

final _image = Uint8List.fromList(List.generate(4096, (i) => i & 0xff));

Uint8List _index() => utf8.encode(
  jsonEncode({
    'format': 1,
    'profile': 'ideaspark_st7789_v1',
    'chip': 'esp32',
    'version': '1.5.0',
    ...flashFields,
    'images': [
      {'offset': 0x20000, 'file': 'deskilo_till.bin', 'size': _image.length, 'sha256': sha256.convert(_image).toString()},
    ],
  }),
);

Matcher _refused(FirmwarePackageProblem problem, [String? detail]) => throwsA(
  isA<FirmwarePackageRefused>()
      .having((e) => e.problem, 'problem', problem)
      .having((e) => e.detail, 'detail', detail ?? anything),
);

void main() {
  test('install.json and the images it names are read, and only those images are kept', () {
    final read = readFirmwarePackageFiles({
      'install.json': _index(),
      'deskilo_till.bin': _image,
      'notes.txt': Uint8List(3),
    });
    expect(read.package.profile, 'ideaspark_st7789_v1');
    expect(read.package.version, '1.5.0');
    expect(read.files.keys, ['deskilo_till.bin']);
  });

  test('without install.json, or with one that is not text, the files are no package', () {
    expect(() => readFirmwarePackageFiles({'deskilo_till.bin': _image}), _refused(FirmwarePackageProblem.unreadable));
    expect(
      () => readFirmwarePackageFiles({'install.json': Uint8List.fromList([0xff, 0xfe, 0x00])}),
      _refused(FirmwarePackageProblem.unreadable),
    );
  });

  test('an image install.json names but that was not picked is said by its name', () {
    expect(
      () => readFirmwarePackageFiles({'install.json': _index()}),
      _refused(FirmwarePackageProblem.imageMissing, 'deskilo_till.bin'),
    );
  });
}
